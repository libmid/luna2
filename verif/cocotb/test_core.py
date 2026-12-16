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

from ahb_mem import AHBRMem


ARCH = "rv32e"
ABI = "ilp32e"
EBREAK = 0x00100073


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
        return [struct.unpack("<I", raw[i : i + 4])[0] for i in range(0, len(raw), 4)]


def read_regs(dut):
    regs = [0]
    for idx in range(1, 16):
        regs.append(int(dut.u_regfile.regs[idx].value))
    return regs


async def run_prog(dut, prog):
    cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())
    mem = AHBRMem(dut, prog)
    cocotb.start_soon(mem.run())

    dut.rst_ni.value = 0
    for _ in range(1):
        await RisingEdge(dut.clk_i)
    dut.rst_ni.value = 1

    illegal = False
    while True:
        await FallingEdge(dut.clk_i)
        if int(dut.illegal_o.value) == 1:
            illegal = True
        if (
            int(dut.u_id_ex.exec_valid.value) == 1
            and int(dut.u_id_ex.u_decoder.instr_i.value) == EBREAK
        ):
            await RisingEdge(dut.clk_i)
            return read_regs(dut), illegal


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
        """
        addi x1, x0, 12
        .word 0x000800b3
        addi x2, x1, 5
        ebreak
        """
    )
    regs, illegal = await run_prog(dut, prog)
    assert illegal
    assert regs[1] == 12
    assert regs[2] == 17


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
