import struct
from cocotb.triggers import FallingEdge, RisingEdge


WORD_BYTES = 4
HALF_BYTES = 2
BYTE_BITS = 8
BYTE_MASK = 0xFF
HALF_MASK = 0xFFFF
WORD_ALIGN_MASK = ~3
HTRANS_NONSEQ = 2
HSIZE_BYTE = 0
HSIZE_HALF = 1
HSIZE_WORD = 2
HRESP_OKAY = 0
NOP = 0x00000013


class AHBMem:
    def __init__(self, dut, program, size=4096):
        self.dut = dut
        self.mem = bytearray(size)
        for idx, word in enumerate(program):
            struct.pack_into("<I", self.mem, idx * WORD_BYTES, word)

    async def run(self):
        i_pending = False
        i_addr = 0
        d_pending = False
        d_addr = 0
        d_size = HSIZE_WORD
        d_write = False

        self.dut.i_hready_i.value = 1
        self.dut.i_hrdata_i.value = 0
        self.dut.i_hresp_i.value = HRESP_OKAY
        self.dut.d_hready_i.value = 1
        self.dut.d_hrdata_i.value = 0
        self.dut.d_hresp_i.value = HRESP_OKAY

        while True:
            await FallingEdge(self.dut.clk_i)
            rst_n = int(self.dut.rst_ni.value)
            i_htrans = int(self.dut.i_htrans_o.value)
            i_haddr = int(self.dut.i_haddr_o.value)
            d_htrans = int(self.dut.d_htrans_o.value)
            d_haddr = int(self.dut.d_haddr_o.value)
            d_hsize = int(self.dut.d_hsize_o.value)
            d_hwrite = int(self.dut.d_hwrite_o.value)

            if rst_n and d_pending and d_write:
                wdata = int(self.dut.d_hwdata_o.value)
                if d_size == HSIZE_BYTE and d_addr < len(self.mem):
                    self.mem[d_addr] = (
                        wdata >> ((d_addr & (WORD_BYTES - 1)) * BYTE_BITS)
                    ) & BYTE_MASK
                elif d_size == HSIZE_HALF and d_addr + (HALF_BYTES - 1) < len(self.mem):
                    val = (wdata >> ((d_addr & HALF_BYTES) * BYTE_BITS)) & HALF_MASK
                    struct.pack_into("<H", self.mem, d_addr, val)
                elif d_size == HSIZE_WORD and d_addr + (WORD_BYTES - 1) < len(self.mem):
                    struct.pack_into("<I", self.mem, d_addr, wdata)

            if not rst_n:
                i_pending = False
                i_addr = 0
                d_pending = False
                d_addr = 0
                d_size = HSIZE_WORD
                d_write = False
            else:
                i_pending = i_htrans == HTRANS_NONSEQ
                i_addr = i_haddr
                d_pending = d_htrans == HTRANS_NONSEQ
                d_addr = d_haddr
                d_size = d_hsize
                d_write = d_hwrite == 1

            await RisingEdge(self.dut.clk_i)
            if i_pending and i_addr + (WORD_BYTES - 1) < len(self.mem):
                self.dut.i_hrdata_i.value = struct.unpack_from("<I", self.mem, i_addr)[
                    0
                ]
            else:
                self.dut.i_hrdata_i.value = NOP if i_pending else 0

            d_word_addr = d_addr & WORD_ALIGN_MASK
            if (
                d_pending
                and not d_write
                and d_word_addr + (WORD_BYTES - 1) < len(self.mem)
            ):
                self.dut.d_hrdata_i.value = struct.unpack_from(
                    "<I", self.mem, d_word_addr
                )[0]
            else:
                self.dut.d_hrdata_i.value = 0

            self.dut.i_hready_i.value = 1
            self.dut.i_hresp_i.value = HRESP_OKAY
            self.dut.d_hready_i.value = 1
            self.dut.d_hresp_i.value = HRESP_OKAY
