#include "Vluna_regfile.h"
#include "tb_sim.h"
#include <array>
#include <cstdint>
#include <random>

static void tick(Sim<Vluna_regfile> &sim, std::array<uint32_t, 16> &model) {
  sim->clk = 0;
  sim->eval();
  sim.dump(5);

  sim->clk = 1;
  sim->eval();
  sim.dump(5);

  if (!sim->rst_n) {
    model.fill(0u);
  } else if (sim->wr_en && sim->wr_addr != 0) {
    model[sim->wr_addr] = sim->wr_data;
  }

  sim->clk = 0;
  sim->eval();
}

static void check_reads(Sim<Vluna_regfile> &sim,
                        const std::array<uint32_t, 16> &model, uint8_t rs1_addr,
                        uint8_t rs2_addr) {
  sim->rs1_addr = rs1_addr;
  sim->rs2_addr = rs2_addr;
  sim->eval();
  if (sim->rs1_data != model[rs1_addr]) {
    sim.fail("[FAIL] rs1=%u got=0x%08x exp=0x%08x", rs1_addr, sim->rs1_data,
             model[rs1_addr]);
  }
  if (sim->rs2_data != model[rs2_addr]) {
    sim.fail("[FAIL] rs2=%u got=0x%08x exp=0x%08x", rs2_addr, sim->rs2_data,
             model[rs2_addr]);
  }
}

static void check_all(Sim<Vluna_regfile> &sim,
                      const std::array<uint32_t, 16> &model) {
  for (uint8_t idx = 0; idx < 16; idx++) {
    check_reads(sim, model, idx, static_cast<uint8_t>(15 - idx));
  }
}

int main(int argc, char **argv) {
  Sim<Vluna_regfile> sim(argc, argv, "build/regfile/regfile.vcd");
  std::array<uint32_t, 16> model{};

  sim->clk = 0;
  sim->rst_n = 0;
  sim->wr_en = 0;
  sim->wr_addr = 0;
  sim->wr_data = 0;
  sim->rs1_addr = 0;
  sim->rs2_addr = 0;
  sim->eval();
  tick(sim, model);
  check_all(sim, model);

  sim->rst_n = 1;
  sim->wr_en = 1;
  sim->wr_addr = 0;
  sim->wr_data = 0xdeadbeefu;
  tick(sim, model);
  check_all(sim, model);

  for (uint8_t idx = 1; idx < 16; idx++) {
    sim->wr_en = 1;
    sim->wr_addr = idx;
    sim->wr_data = 0xa5a50000u | idx;
    tick(sim, model);
  }
  check_all(sim, model);
  for (uint8_t idx = 0; idx < 16; idx++) {
    check_reads(sim, model, idx, idx);
  }

  sim->wr_en = 0;
  sim->wr_addr = 5;
  sim->wr_data = 0x12345678u;
  tick(sim, model);
  check_all(sim, model);

  sim->rst_n = 0;
  sim->eval();
  model.fill(0u);
  check_all(sim, model);
  tick(sim, model);
  check_all(sim, model);

  std::mt19937 rng(1);
  for (int cycle = 0; cycle < 10000; cycle++) {
    bool rst_n = (rng() % 500) != 0;
    uint8_t wr_en = static_cast<uint8_t>(rng() & 1u);
    uint8_t wr_addr = static_cast<uint8_t>(rng() & 0xfu);
    uint32_t wr_data = rng();
    uint8_t rs1_addr = static_cast<uint8_t>(rng() & 0xfu);
    uint8_t rs2_addr = static_cast<uint8_t>(rng() & 0xfu);

    sim->rst_n = rst_n ? 1 : 0;
    sim->wr_en = wr_en;
    sim->wr_addr = wr_addr;
    sim->wr_data = wr_data;
    if (!rst_n) {
      sim->eval();
      model.fill(0u);
      check_all(sim, model);
    }
    tick(sim, model);
    check_reads(sim, model, rs1_addr, rs2_addr);
  }

  return 0;
}
