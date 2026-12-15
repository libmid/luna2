#include "Vluna_alu.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <random>

static uint32_t ref(uint32_t a, uint32_t b, uint8_t op) {
  uint32_t sh = b & 31u;
  switch (op) {
  case 0:
    return a + b;
  case 1:
    return a - b;
  case 2:
    return a << sh;
  case 3:
    return (static_cast<int32_t>(a) < static_cast<int32_t>(b)) ? 1u : 0u;
  case 4:
    return (a < b) ? 1u : 0u;
  case 5:
    return a ^ b;
  case 6:
    return a >> sh;
  case 7:
    return static_cast<uint32_t>(static_cast<int32_t>(a) >> sh);
  case 8:
    return a | b;
  case 9:
    return a & b;
  default:
    return 0u;
  }
}

static void check(Vluna_alu *dut, VerilatedVcdC *trace, uint64_t &sim_time,
                  uint32_t a, uint32_t b, uint8_t op) {
  dut->a = a;
  dut->b = b;
  dut->op = op;
  dut->eval();
  trace->dump(sim_time++);
  uint32_t exp = ref(a, b, op);
  if (dut->out != exp) {
    std::fprintf(stderr,
                 "[FAIL] op=%u a=0x%08x b=0x%08x got=0x%08x exp=0x%08x\n", op,
                 a, b, dut->out, exp);
    trace->close();
    delete trace;
    std::exit(1);
  }
}

int main(int argc, char **argv) {
  Verilated::commandArgs(argc, argv);
  Verilated::traceEverOn(true);
  Vluna_alu *dut = new Vluna_alu;
  VerilatedVcdC *trace = new VerilatedVcdC;
  dut->trace(trace, 99);
  trace->open("build/alu/alu.vcd");
  uint64_t sim_time = 0;

  const uint32_t v[] = {0x00000000u, 0x00000001u, 0xffffffffu, 0x7fffffffu,
                        0x80000000u, 0x55555555u, 0xaaaaaaaau, 0xffffffe0u,
                        0xffffffe1u, 0x0000001fu};

  for (uint8_t op = 0; op < 16; op++) {
    for (uint32_t a : v) {
      for (uint32_t b : v) {
        check(dut, trace, sim_time, a, b, op);
      }
    }
  }

  // Google told me this is the best way to generate 32-bit random numbers.
  // Also the name looks cool.
  std::mt19937 rng(1);
  for (int i = 0; i < 10000; i++) {
    uint32_t a = rng();
    uint32_t b = rng();
    uint8_t op = static_cast<uint8_t>(rng() & 0xfu);
    check(dut, trace, sim_time, a, b, op);
  }

  trace->close();
  delete trace;
  delete dut;
  return 0;
}
