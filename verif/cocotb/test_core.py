import os
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, RisingEdge
from cocotb_tools.runner import get_runner

from ahb_mem import AHBMem


ARCH = "rv32e_zicsr"
ABI = "ilp32e"
EBREAK = 0x00100073
NUM_REGS = 16
CLK_PERIOD_NS = 10
RESET_CYCLES = 1
MAX_CYCLES = 2000
WORD_BYTES = 4
ILLEGAL = 0x000800B3


def assemble(asm_text):
    with tempfile.TemporaryDirectory() as tmpdir:
        src_path = Path(tmpdir) / "prog.S"
        elf_path = Path(tmpdir) / "prog.elf"
        bin_path = Path(tmpdir) / "prog.bin"
        src_path.write_text(".text\n.globl _start\n_start:\n" + asm_text + "\n")
        subprocess.run(
            [
                "riscv64-unknown-elf-gcc",
                f"-march={ARCH}",
                f"-mabi={ABI}",
                "-nostdlib",
                "-Wl,-Ttext=0x0",
                str(src_path),
                "-o",
                str(elf_path),
            ],
            check=True,
        )
        subprocess.run(
            [
                "riscv64-unknown-elf-objcopy",
                "-O",
                "binary",
                str(elf_path),
                str(bin_path),
            ],
            check=True,
        )
        raw = bin_path.read_bytes()
        return [
            struct.unpack("<I", raw[i : i + WORD_BYTES])[0]
            for i in range(0, len(raw), WORD_BYTES)
        ]


def read_regs(dut):
    regs = [0]
    for idx in range(1, NUM_REGS):
        regs.append(int(dut.u_regfile.regs[idx].value))
    return regs


async def run_prog(dut, prog, max_cycles=MAX_CYCLES, on_cycle=None):
    clk_task = cocotb.start_soon(Clock(dut.clk_i, CLK_PERIOD_NS, unit="ns").start())
    mem = AHBMem(dut, prog)
    mem_task = cocotb.start_soon(mem.run())

    try:
        dut.irq_soft_i.value = 0
        dut.irq_timer_i.value = 0
        dut.irq_ext_i.value = 0
        dut.rst_ni.value = 0
        for _ in range(RESET_CYCLES):
            await RisingEdge(dut.clk_i)
        for idx in range(1, NUM_REGS):
            dut.u_regfile.regs[idx].value = 0
        dut.rst_ni.value = 1

        illegal = False
        for _ in range(max_cycles):
            await FallingEdge(dut.clk_i)
            if on_cycle is not None:
                on_cycle(dut)
            if int(dut.illegal_o.value) == 1:
                illegal = True
            if (
                int(dut.u_id_ex.exec_valid.value) == 1
                and int(dut.u_id_ex.u_decoder.instr_i.value) == EBREAK
            ):
                await RisingEdge(dut.clk_i)
                return read_regs(dut), illegal

        raise AssertionError("Program did not hit ebreak within max_cycles")
    finally:
        mem_task.cancel()
        clk_task.cancel()


@cocotb.test()
async def test_alu(dut):
    prog = assemble(
        """
        lui   x1, 0x12345
        auipc x2, 0
        addi  x3, x0, -1
        addi  x0, x0, 99
        add   x4, x1, x3
        sub   x5, x1, x3
        andi  x6, x1, 0xff
        ori   x7, x0, 0x5a
        xor   x8, x6, x7
        slli  x9, x7, 4
        srli  x10, x3, 28
        srai  x11, x3, 4
        slt   x12, x3, x7
        sltu  x13, x3, x7
        ebreak
        """
    )
    regs, illegal = await run_prog(dut, prog)
    assert not illegal
    assert regs[0] == 0
    assert regs[1] == 0x12345000
    assert regs[2] == 0x00000004
    assert regs[3] == 0xFFFFFFFF
    assert regs[4] == 0x12344FFF
    assert regs[5] == 0x12345001
    assert regs[6] == 0x00000000
    assert regs[7] == 0x0000005A
    assert regs[8] == 0x0000005A
    assert regs[9] == 0x000005A0
    assert regs[10] == 0x0000000F
    assert regs[11] == 0xFFFFFFFF
    assert regs[12] == 1
    assert regs[13] == 0


@cocotb.test()
async def test_branches(dut):
    prog = assemble(
        """
        addi x1, x0, 1
        addi x2, x0, 10
        addi x3, x0, 0
    loop:
        add  x3, x3, x1
        addi x1, x1, 1
        ble  x1, x2, loop
        addi x4, x0, -1
        addi x5, x0, 1
        beq  x5, x5, ok_eq
        addi x3, x0, 0
    ok_eq:
        bne  x4, x5, ok_ne
        addi x3, x0, 0
    ok_ne:
        blt  x4, x5, ok_lt
        addi x3, x0, 0
    ok_lt:
        bge  x5, x4, ok_ge
        addi x3, x0, 0
    ok_ge:
        bltu x5, x4, ok_ltu
        addi x3, x0, 0
    ok_ltu:
        bgeu x4, x5, ok_geu
        addi x3, x0, 0
    ok_geu:
        ebreak
        """
    )
    regs, illegal = await run_prog(dut, prog)
    assert not illegal
    assert regs[3] == 55


@cocotb.test()
async def test_jumps(dut):
    prog = assemble(
        """
        addi x10, x0, 21
        jal  x1, double_fn
        addi x11, x10, 8
        ebreak
    double_fn:
        add  x10, x10, x10
        jalr x0, 0(x1)
        """
    )
    regs, illegal = await run_prog(dut, prog)
    assert not illegal
    assert regs[1] == 0x00000008
    assert regs[10] == 42
    assert regs[11] == 50


@cocotb.test()
async def test_illegal(dut):
    prog = assemble(
        f"""
        la   x14, trap_handler
        csrw mtvec, x14
        addi x1, x0, 12
        .word {ILLEGAL:#x}
        addi x2, x1, 5
        ebreak
    trap_handler:
        csrr x15, mepc
        addi x15, x15, 4
        csrw mepc, x15
        mret
        """
    )
    regs, illegal = await run_prog(dut, prog)
    assert illegal
    assert regs[1] == 12
    assert regs[2] == 17


@cocotb.test()
async def test_load_store(dut):
    prog = assemble(
        """
        addi x1, x0, 0x200
        lui  x2, 0x12345
        addi x2, x2, 0x678
        sw   x2, 0(x1)
        lw   x3, 0(x1)
        addi x4, x3, 1
        addi x5, x0, 0x80
        sb   x5, 5(x1)
        lb   x6, 5(x1)
        lbu  x7, 5(x1)
        sb   x5, 7(x1)
        lbu  x8, 7(x1)
        lui  x9, 0x8
        addi x9, x9, 1
        sh   x9, 10(x1)
        lh   x10, 10(x1)
        lhu  x11, 10(x1)
        ebreak
        """
    )
    regs, illegal = await run_prog(dut, prog)
    assert not illegal
    assert regs[3] == 0x12345678
    assert regs[4] == 0x12345679
    assert regs[6] == 0xFFFFFF80
    assert regs[7] == 0x00000080
    assert regs[8] == 0x00000080
    assert regs[10] == 0xFFFF8001
    assert regs[11] == 0x00008001


@cocotb.test()
async def test_stack(dut):
    prog = assemble(
        """
        addi x2, x0, 0x400
        addi x10, x0, 7
        jal  x1, fib
        ebreak
    fib:
        addi x5, x0, 2
        blt  x10, x5, fib_base
        addi x2, x2, -12
        sw   x1, 8(x2)
        sw   x10, 4(x2)
        sw   x8, 0(x2)
        addi x10, x10, -1
        jal  x1, fib
        add  x8, x10, x0
        lw   x10, 4(x2)
        addi x10, x10, -2
        jal  x1, fib
        add  x10, x8, x10
        lw   x8, 0(x2)
        lw   x1, 8(x2)
        addi x2, x2, 12
    fib_base:
        jalr x0, 0(x1)
        """
    )
    regs, illegal = await run_prog(dut, prog, max_cycles=2000)
    assert not illegal
    assert regs[10] == 13
    assert regs[2] == 0x400


@cocotb.test()
async def test_misaligned(dut):
    prog = assemble(
        """
        la   x14, trap_handler
        csrw mtvec, x14
        addi x1, x0, 0x200
        addi x3, x0, 0x55
        lw   x3, 1(x1)
        lh   x3, 1(x1)
        addi x4, x3, 1
        ebreak
    trap_handler:
        csrr x15, mepc
        addi x15, x15, 4
        csrw mepc, x15
        mret
        """
    )
    regs, illegal = await run_prog(dut, prog)
    assert not illegal
    assert regs[3] == 0x55
    assert regs[4] == 0x56


@cocotb.test()
async def test_csr(dut):
    prog = assemble(
        """
        csrr   x1, mhartid
        csrr   x2, misa
        addi   x3, x0, 0x2a
        csrrw  x4, mscratch, x3
        csrrsi x5, mscratch, 0x15
        csrrci x6, mscratch, 0x0a
        csrr   x7, mscratch
        addi   x8, x0, -1
        csrw   mstatus, x8
        csrr   x9, mstatus
        csrw   mepc, x8
        csrr   x10, mepc
        csrw   mtvec, x8
        csrr   x11, mtvec
        la     x14, trap_handler
        csrw   mtvec, x14
        csrw   mhartid, x3
        ebreak
    trap_handler:
        csrr   x15, mepc
        addi   x15, x15, 4
        csrw   mepc, x15
        mret
        """
    )
    regs, illegal = await run_prog(dut, prog)
    assert illegal
    assert regs[1] == 0x00000000
    assert regs[2] == 0x40000010
    assert regs[4] == 0x00000000
    assert regs[5] == 0x0000002A
    assert regs[6] == 0x0000003F
    assert regs[7] == 0x00000035
    assert regs[9] == 0x00001888
    assert regs[10] == 0xFFFFFFFC
    assert regs[11] == 0xFFFFFFC1

    prog = assemble(
        """
        csrw   minstret, x0
        csrr   x1, minstret
        csrr   x2, minstret
        addi   x12, x0, 1
        addi   x12, x12, 1
        addi   x12, x12, 1
        csrr   x3, minstret
        csrw   mcycleh, x0
        addi   x12, x0, -2
        csrw   mcycle, x12
        addi   x12, x0, 1
        addi   x12, x12, 1
        addi   x12, x12, 1
        csrr   x4, mcycleh
        addi   x12, x0, 5
        csrw   mcountinhibit, x12
        csrr   x5, mcountinhibit
        csrr   x6, mcycle
        csrr   x7, minstret
        addi   x12, x0, 1
        addi   x12, x12, 1
        csrr   x8, mcycle
        csrr   x9, minstret
        csrw   mcountinhibit, x0
        addi   x12, x0, 1
        addi   x12, x12, 1
        csrr   x10, mcycle
        csrr   x11, minstret
        ebreak
        """
    )
    regs, illegal = await run_prog(dut, prog)
    assert not illegal
    assert regs[1] == 0
    assert regs[2] == 1
    assert regs[3] == 5
    assert regs[4] == 1
    assert regs[5] == 5
    assert regs[6] == regs[8]
    assert regs[7] == regs[9]
    assert regs[10] > regs[8]
    assert regs[11] > regs[9]


@cocotb.test()
async def test_traps(dut):
    prog = assemble(
        """
        la     x14, trap_handler
        csrw   mtvec, x14
        addi   x12, x0, 0x200
        csrsi  mstatus, 8
        ecall
        addi   x11, x0, 0x240
        lw     x10, 1(x11)
        sw     x11, 2(x11)
        addi   x10, x0, 0x77
        addi   x13, x0, 2
        jalr   x10, 0(x13)
        csrr   x9, mstatus
        addi   x12, x0, 0x200
        lw     x1, 0(x12)
        lw     x2, 4(x12)
        lw     x3, 8(x12)
        lw     x4, 12(x12)
        lw     x5, 16(x12)
        lw     x6, 20(x12)
        lw     x7, 24(x12)
        lw     x8, 28(x12)
        ebreak
    trap_handler:
        csrr   x14, mcause
        sw     x14, 0(x12)
        csrr   x14, mstatus
        sw     x14, 4(x12)
        addi   x12, x12, 8
        csrr   x15, mepc
        addi   x15, x15, 4
        csrw   mepc, x15
        mret
        """
    )
    regs, illegal = await run_prog(dut, prog)
    assert not illegal
    assert regs[1] == 11
    assert regs[2] == 0x00001880
    assert regs[3] == 4
    assert regs[4] == 0x00001880
    assert regs[5] == 6
    assert regs[6] == 0x00001880
    assert regs[7] == 0
    assert regs[8] == 0x00001880
    assert regs[9] == 0x00001888
    assert regs[10] == 0x77


@cocotb.test()
async def test_irq(dut):
    prog = assemble(
        """
        la     x14, direct_handler
        csrw   mtvec, x14
        lui    x15, 0x1
        addi   x15, x15, -0x778
        csrw   mie, x15
        csrsi  mstatus, 8
        addi   x2, x0, 1
    wait_direct:
        beq    x3, x0, wait_direct
        ebreak
    direct_handler:
        csrr   x1, mcause
        csrr   x4, mip
        addi   x3, x0, 1
        mret
        """
    )

    def direct_on_cycle(d):
        if int(d.u_regfile.regs[3].value) == 1:
            d.irq_soft_i.value = 0
            d.irq_timer_i.value = 0
            d.irq_ext_i.value = 0
        elif int(d.u_regfile.regs[2].value) == 1:
            d.irq_soft_i.value = 1
            d.irq_timer_i.value = 1
            d.irq_ext_i.value = 1

    regs, illegal = await run_prog(dut, prog, on_cycle=direct_on_cycle)
    assert not illegal
    assert regs[1] == 0x8000000B
    assert regs[4] == 0x00000888

    prog = assemble(
        """
        addi   x14, x0, 0x101
        csrw   mtvec, x14
        lui    x15, 0x1
        addi   x15, x15, -0x778
        csrw   mie, x15
        csrsi  mstatus, 8
        ecall
        addi   x11, x0, 1
    wait_msi:
        beq    x2, x0, wait_msi
        addi   x11, x0, 2
    wait_mti:
        beq    x3, x0, wait_mti
        addi   x11, x0, 3
    wait_mei:
        beq    x4, x0, wait_mei
        ebreak
        .org   0x100
        j      exc_handler
        .org   0x10c
        j      msi_handler
        .org   0x11c
        j      mti_handler
        .org   0x12c
        j      mei_handler
        .org   0x130
    exc_handler:
        addi   x1, x1, 1
        csrr   x15, mepc
        addi   x15, x15, 4
        csrw   mepc, x15
        mret
    msi_handler:
        addi   x2, x2, 1
        addi   x12, x0, 1
        mret
    mti_handler:
        addi   x3, x3, 1
        addi   x12, x0, 2
        mret
    mei_handler:
        addi   x4, x4, 1
        addi   x12, x0, 3
        mret
        """
    )

    def vec_on_cycle(d):
        req = int(d.u_regfile.regs[11].value)
        ack = int(d.u_regfile.regs[12].value)
        d.irq_soft_i.value = 1 if (req == 1 and ack < 1) else 0
        d.irq_timer_i.value = 1 if (req == 2 and ack < 2) else 0
        d.irq_ext_i.value = 1 if (req == 3 and ack < 3) else 0

    regs, illegal = await run_prog(dut, prog, on_cycle=vec_on_cycle)
    assert not illegal
    assert regs[1] == 1
    assert regs[2] == 1
    assert regs[3] == 1
    assert regs[4] == 1

    prog = assemble(
        """
        la     x14, wfi_handler
        csrw   mtvec, x14
        addi   x15, x0, 0x80
        csrw   mie, x15
        csrci  mstatus, 8
        wfi
        addi   x6, x0, 42
        csrsi  mstatus, 8
        wfi
        addi   x8, x0, 99
        ebreak
    wfi_handler:
        csrr   x9, mcause
        addi   x5, x5, 1
        addi   x7, x0, 1
        mret
        """
    )

    wfi_state = {"stall_cycles": 0, "phase": 0, "pulse": 0}

    def wfi_on_cycle(d):
        stalled = int(d.u_id_ex.wfi_stall.value) == 1
        if wfi_state["phase"] == 0:
            if stalled:
                wfi_state["stall_cycles"] += 1
                if wfi_state["stall_cycles"] >= 5:
                    assert int(d.wfi_o.value) == 1
                    d.irq_timer_i.value = 1
                    wfi_state["phase"] = 1
                    wfi_state["pulse"] = 1
        elif wfi_state["phase"] == 1:
            if wfi_state["pulse"] > 0:
                wfi_state["pulse"] -= 1
            else:
                d.irq_timer_i.value = 0
                wfi_state["stall_cycles"] = 0
                wfi_state["phase"] = 2
        elif wfi_state["phase"] == 2:
            if stalled:
                wfi_state["stall_cycles"] += 1
                if wfi_state["stall_cycles"] >= 5:
                    assert int(d.wfi_o.value) == 1
                    d.irq_timer_i.value = 1
                    wfi_state["phase"] = 3
        elif wfi_state["phase"] == 3:
            if int(d.u_regfile.regs[7].value) == 1:
                d.irq_timer_i.value = 0

    regs, illegal = await run_prog(dut, prog, on_cycle=wfi_on_cycle)
    assert not illegal
    assert regs[5] == 1
    assert regs[6] == 42
    assert regs[8] == 99
    assert regs[9] == 0x80000007


def test_luna_core():
    root = Path(__file__).resolve().parents[2]
    srcs = [
        root / line.strip()
        for line in (root / "rtl/luna_core.f").read_text().splitlines()
        if line.strip()
    ]
    runner = get_runner("verilator")
    runner.build(
        sources=srcs,
        hdl_toplevel="luna_core_top",
        build_dir=root / "build/cocotb",
        build_args=[
            "--sv",
            "-Wall",
            str(root / "verif/lint/verilator.vlt"),
            "--public-flat-rw",
        ],
        waves=True,
    )
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    runner.test(
        hdl_toplevel="luna_core_top",
        test_module="test_core",
        test_dir=root / "build/cocotb",
        waves=True,
        extra_env={
            "PYTHONPATH": os.pathsep.join(
                [str(Path(__file__).resolve().parent), os.environ.get("PYTHONPATH", "")]
            )
        },
    )
