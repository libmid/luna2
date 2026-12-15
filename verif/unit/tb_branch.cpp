#include "Vluna_branch.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <random>

static bool expected_taken(uint32_t rs1_data, uint32_t rs2_data,
                           uint8_t br_op) {
  switch (br_op) {
  case 1:
    return rs1_data == rs2_data;
  case 2:
    return rs1_data != rs2_data;
  case 3:
    return static_cast<int32_t>(rs1_data) < static_cast<int32_t>(rs2_data);
  case 4:
    return static_cast<int32_t>(rs1_data) >= static_cast<int32_t>(rs2_data);
  case 5:
    return rs1_data < rs2_data;
  case 6:
    return rs1_data >= rs2_data;
  default:
    return false;
  }
}

static void check(Vluna_branch *dut, VerilatedVcdC *trace, uint64_t &sim_time,
                  uint32_t rs1_data, uint32_t rs2_data, uint8_t br_op) {
  dut->rs1_data = rs1_data;
  dut->rs2_data = rs2_data;
  dut->br_op = br_op;
  dut->eval();
  trace->dump(sim_time++);

  uint8_t exp = expected_taken(rs1_data, rs2_data, br_op) ? 1u : 0u;
  if (dut->taken != exp) {
    std::fprintf(stderr, "[FAIL] op=%u rs1=0x%08x rs2=0x%08x got=%u exp=%u\n",
                 br_op, rs1_data, rs2_data, dut->taken, exp);
    trace->close();
    delete trace;
    std::exit(1);
  }
}

int main(int argc, char **argv) {
  Verilated::commandArgs(argc, argv);
  Verilated::traceEverOn(true);
  Vluna_branch *dut = new Vluna_branch;
  VerilatedVcdC *trace = new VerilatedVcdC;
  dut->trace(trace, 99);
  trace->open("build/branch/branch.vcd");
  uint64_t sim_time = 0;

  const uint32_t vals[] = {0x00000000u, 0x00000001u, 0xffffffffu, 0x7fffffffu,
                           0x80000000u, 0x55555555u, 0xaaaaaaaau};

  for (uint8_t br_op = 0; br_op < 8; br_op++) {
    for (uint32_t rs1_data : vals) {
      for (uint32_t rs2_data : vals) {
        check(dut, trace, sim_time, rs1_data, rs2_data, br_op);
      }
    }
  }

  std::mt19937 rng(1);
  for (int i = 0; i < 10000; i++) {
    uint32_t rs1_data = rng();
    uint32_t rs2_data = rng();
    uint8_t br_op = static_cast<uint8_t>(rng() & 0x7u);
    check(dut, trace, sim_time, rs1_data, rs2_data, br_op);
  }

  trace->close();
  delete trace;
  delete dut;
  return 0;
}
