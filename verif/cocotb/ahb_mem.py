from cocotb.triggers import FallingEdge, RisingEdge

NOP = 0x00000013


class AHBRMem:
    def __init__(self, dut, prog):
        self.dut = dut
        self.mem = prog

    async def run(self):
        pending = False
        addr = 0

        self.dut.i_hready_i.value = 1
        self.dut.i_hrdata_i.value = 0
        self.dut.i_hresp_i.value = 0

        while True:
            await FallingEdge(self.dut.clk_i)
            rst_n = int(self.dut.rst_ni.value)
            htrans = int(self.dut.i_htrans_o.value)
            haddr = int(self.dut.i_haddr_o.value)

            if not rst_n:
                pending = False
                addr = 0
            else:
                pending = htrans == 2
                addr = haddr

            await RisingEdge(self.dut.clk_i)

            if pending:
                self.dut.i_hrdata_i.value = (
                    self.mem[addr >> 2] if (addr >> 2) < len(self.mem) else NOP
                )
            else:
                self.dut.i_hrdata_i.value = 0
            self.dut.i_hready_i.value = 1
            self.dut.i_hresp_i.value = 0
