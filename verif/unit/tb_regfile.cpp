#include "Vluna_regfile.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include <array>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <random>

static void tick(Vluna_regfile *dut, VerilatedVcdC *trace, uint64_t &sim_time,
                 std::array<uint32_t, 16> &model) {
  dut->clk = 0;
  dut->eval();
  trace->dump(sim_time);
  sim_time += 5;

  dut->clk = 1;
  dut->eval();
  trace->dump(sim_time);
  sim_time += 5;

  if (!dut->rst_n) {
    model.fill(0u);
  } else if (dut->wr_en && dut->wr_addr != 0) {
    model[dut->wr_addr] = dut->wr_data;
  }

  dut->clk = 0;
  dut->eval();
}

static void check_reads(Vluna_regfile *dut, VerilatedVcdC *trace,
                        uint64_t &sim_time,
                        const std::array<uint32_t, 16> &model, uint8_t rs1_addr,
                        uint8_t rs2_addr) {
  dut->rs1_addr = rs1_addr;
  dut->rs2_addr = rs2_addr;
  dut->eval();
  if (dut->rs1_data != model[rs1_addr]) {
    trace->dump(sim_time);
    trace->close();
    delete trace;
    std::fprintf(stderr, "[FAIL] rs1=%u got=0x%08x exp=0x%08x\n", rs1_addr,
                 dut->rs1_data, model[rs1_addr]);
    std::exit(1);
  }
  if (dut->rs2_data != model[rs2_addr]) {
    trace->dump(sim_time);
    trace->close();
    delete trace;
    std::fprintf(stderr, "[FAIL] rs2=%u got=0x%08x exp=0x%08x\n", rs2_addr,
                 dut->rs2_data, model[rs2_addr]);
    std::exit(1);
  }
}

static void check_all(Vluna_regfile *dut, VerilatedVcdC *trace,
                      uint64_t &sim_time,
                      const std::array<uint32_t, 16> &model) {
  for (uint8_t idx = 0; idx < 16; idx++) {
    check_reads(dut, trace, sim_time, model, idx,
                static_cast<uint8_t>(15 - idx));
  }
}

int main(int argc, char **argv) {
  Verilated::commandArgs(argc, argv);
  Verilated::traceEverOn(true);
  Vluna_regfile *dut = new Vluna_regfile;
  VerilatedVcdC *trace = new VerilatedVcdC;
  dut->trace(trace, 99);
  trace->open("build/regfile/regfile.vcd");
  uint64_t sim_time = 0;

  std::array<uint32_t, 16> model{};

  dut->clk = 0;
  dut->rst_n = 0;
  dut->wr_en = 0;
  dut->wr_addr = 0;
  dut->wr_data = 0;
  dut->rs1_addr = 0;
  dut->rs2_addr = 0;
  dut->eval();
  tick(dut, trace, sim_time, model);
  check_all(dut, trace, sim_time, model);

  dut->rst_n = 1;
  dut->wr_en = 1;
  dut->wr_addr = 0;
  dut->wr_data = 0xdeadbeefu;
  tick(dut, trace, sim_time, model);
  check_all(dut, trace, sim_time, model);

  for (uint8_t idx = 1; idx < 16; idx++) {
    dut->wr_en = 1;
    dut->wr_addr = idx;
    dut->wr_data = 0xa5a50000u | idx;
    tick(dut, trace, sim_time, model);
  }
  check_all(dut, trace, sim_time, model);
  for (uint8_t idx = 0; idx < 16; idx++) {
    check_reads(dut, trace, sim_time, model, idx, idx);
  }

  dut->wr_en = 0;
  dut->wr_addr = 5;
  dut->wr_data = 0x12345678u;
  tick(dut, trace, sim_time, model);
  check_all(dut, trace, sim_time, model);

  dut->rst_n = 0;
  dut->eval();
  model.fill(0u);
  check_all(dut, trace, sim_time, model);
  tick(dut, trace, sim_time, model);
  check_all(dut, trace, sim_time, model);

  std::mt19937 rng(1);
  for (int cycle = 0; cycle < 10000; cycle++) {
    bool rst_n = (rng() % 500) != 0;
    uint8_t wr_en = static_cast<uint8_t>(rng() & 1u);
    uint8_t wr_addr = static_cast<uint8_t>(rng() & 0xfu);
    uint32_t wr_data = rng();
    uint8_t rs1_addr = static_cast<uint8_t>(rng() & 0xfu);
    uint8_t rs2_addr = static_cast<uint8_t>(rng() & 0xfu);

    dut->rst_n = rst_n ? 1 : 0;
    dut->wr_en = wr_en;
    dut->wr_addr = wr_addr;
    dut->wr_data = wr_data;
    if (!rst_n) {
      dut->eval();
      model.fill(0u);
      check_all(dut, trace, sim_time, model);
    }
    tick(dut, trace, sim_time, model);
    check_reads(dut, trace, sim_time, model, rs1_addr, rs2_addr);
  }

  trace->dump(sim_time);
  trace->close();
  delete trace;
  delete dut;
  return 0;
}
