#include "Vluna_decoder.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <random>

static bool expected_illegal(uint32_t instr) {
  uint8_t opcode = static_cast<uint8_t>(instr & 0x7fu);
  uint8_t funct3 = static_cast<uint8_t>((instr >> 12) & 0x7u);
  bool use_rd = false;
  bool use_rs1 = false;
  bool use_rs2 = false;
  bool op_illegal = false;

  switch (opcode) {
  case 0x37:
  case 0x17:
  case 0x6f:
    use_rd = true;
    break;
  case 0x67:
  case 0x03:
  case 0x13:
    use_rd = true;
    use_rs1 = true;
    break;
  case 0x63:
  case 0x23:
    use_rs1 = true;
    use_rs2 = true;
    break;
  case 0x33:
    use_rd = true;
    use_rs1 = true;
    use_rs2 = true;
    break;
  case 0x0f:
    op_illegal = (funct3 != 0);
    break;
  case 0x73:
    op_illegal = (instr != 0x00000073u) && (instr != 0x00100073u);
    break;
  default:
    op_illegal = true;
    break;
  }

  bool reg_illegal = (use_rd && ((instr >> 11) & 1u)) ||
                     (use_rs1 && ((instr >> 19) & 1u)) ||
                     (use_rs2 && ((instr >> 24) & 1u));
  return op_illegal || reg_illegal;
}

static void check(Vluna_decoder *dut, VerilatedVcdC *trace, uint64_t &sim_time,
                  uint32_t instr) {
  dut->instr = instr;
  dut->eval();
  trace->dump(sim_time++);

  uint8_t exp_opcode = static_cast<uint8_t>(instr & 0x7fu);
  uint8_t exp_rd = static_cast<uint8_t>((instr >> 7) & 0xfu);
  uint8_t exp_funct3 = static_cast<uint8_t>((instr >> 12) & 0x7u);
  uint8_t exp_rs1 = static_cast<uint8_t>((instr >> 15) & 0xfu);
  uint8_t exp_rs2 = static_cast<uint8_t>((instr >> 20) & 0xfu);
  uint8_t exp_funct7 = static_cast<uint8_t>((instr >> 25) & 0x7fu);
  uint8_t exp_illegal = expected_illegal(instr) ? 1u : 0u;

  if (dut->opcode != exp_opcode || dut->rd_addr != exp_rd ||
      dut->rs1_addr != exp_rs1 || dut->rs2_addr != exp_rs2 ||
      dut->funct3 != exp_funct3 || dut->funct7 != exp_funct7 ||
      dut->illegal != exp_illegal) {
    std::fprintf(
        stderr,
        "[FAIL] instr=0x%08x ill=%u(exp %u) op=0x%02x rd=%u rs1=%u rs2=%u\n",
        instr, dut->illegal, exp_illegal, dut->opcode, dut->rd_addr,
        dut->rs1_addr, dut->rs2_addr);
    trace->close();
    delete trace;
    std::exit(1);
  }
}

int main(int argc, char **argv) {
  Verilated::commandArgs(argc, argv);
  Verilated::traceEverOn(true);
  Vluna_decoder *dut = new Vluna_decoder;
  VerilatedVcdC *trace = new VerilatedVcdC;
  dut->trace(trace, 99);
  trace->open("build/decoder/decoder.vcd");
  uint64_t sim_time = 0;

  const uint32_t directed[] = {
      0x123450b7u, 0x89abc117u, 0x010001efu, 0x004100e7u, 0x00208463u,
      0x00812183u, 0x00312223u, 0x00510113u, 0x403100b3u, 0x0ff0000fu,
      0x00000073u, 0x00100073u, 0xfffff0b7u, 0xfffff117u, 0xfffff1efu,
      0x000008b7u, 0x00000817u, 0x0000086fu, 0x000800e7u, 0x000008e7u,
      0x00080063u, 0x01000063u, 0x00080023u, 0x01000023u, 0x000800b3u,
      0x010000b3u, 0x000008b3u, 0x0000100fu, 0x00200073u, 0x00000000u,
      0xffffffffu, 0x55555555u,
  };

  for (uint32_t instr : directed) {
    check(dut, trace, sim_time, instr);
  }

  const uint8_t valid_opcodes[] = {
      0x37, 0x17, 0x6f, 0x67, 0x63, 0x03, 0x23, 0x13, 0x33, 0x0f, 0x73,
  };

  std::mt19937 rng(1);
  for (int i = 0; i < 10000; i++) {
    check(dut, trace, sim_time, rng());
  }
  for (int i = 0; i < 2000; i++) {
    uint32_t instr = (rng() & ~0x7fu) | valid_opcodes[rng() % 11];
    check(dut, trace, sim_time, instr);
  }

  trace->close();
  delete trace;
  delete dut;
  return 0;
}
