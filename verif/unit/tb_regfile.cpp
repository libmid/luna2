#include "Vluna_regfile.h"
#include "tb_sim.h"
#include <array>
#include <cstdint>
#include <random>

static void tick(Sim<Vluna_regfile> &sim, std::array<uint32_t, 16> &model) {
  sim->clk_i = 0;
  sim->eval();
  sim.dump(5);

  sim->clk_i = 1;
  sim->eval();
  sim.dump(5);

  if (!sim->rst_ni) {
    model.fill(0u);
  } else if (sim->wr_en_i && sim->wr_addr_i != 0) {
    model[sim->wr_addr_i] = sim->wr_data_i;
  }

  sim->clk_i = 0;
  sim->eval();
}

static void check_reads(Sim<Vluna_regfile> &sim,
                        const std::array<uint32_t, 16> &model, uint8_t rs1_addr,
                        uint8_t rs2_addr) {
  sim->rs1_addr_i = rs1_addr;
  sim->rs2_addr_i = rs2_addr;
  sim->eval();
  if (sim->rs1_data_o != model[rs1_addr]) {
    sim.fail("[FAIL] rs1=%u got=0x%08x exp=0x%08x", rs1_addr, sim->rs1_data_o,
             model[rs1_addr]);
  }
  if (sim->rs2_data_o != model[rs2_addr]) {
    sim.fail("[FAIL] rs2=%u got=0x%08x exp=0x%08x", rs2_addr, sim->rs2_data_o,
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

  sim->clk_i = 0;
  sim->rst_ni = 0;
  sim->wr_en_i = 0;
  sim->wr_addr_i = 0;
  sim->wr_data_i = 0;
  sim->rs1_addr_i = 0;
  sim->rs2_addr_i = 0;
  sim->eval();
  tick(sim, model);
  check_all(sim, model);

  sim->rst_ni = 1;
  sim->wr_en_i = 1;
  sim->wr_addr_i = 0;
  sim->wr_data_i = 0xdeadbeefu;
  tick(sim, model);
  check_all(sim, model);

  for (uint8_t idx = 1; idx < 16; idx++) {
    sim->wr_en_i = 1;
    sim->wr_addr_i = idx;
    sim->wr_data_i = 0xa5a50000u | idx;
    tick(sim, model);
  }
  check_all(sim, model);
  for (uint8_t idx = 0; idx < 16; idx++) {
    check_reads(sim, model, idx, idx);
  }

  sim->wr_en_i = 0;
  sim->wr_addr_i = 5;
  sim->wr_data_i = 0x12345678u;
  tick(sim, model);
  check_all(sim, model);

  sim->rst_ni = 0;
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

    sim->rst_ni = rst_n ? 1 : 0;
    sim->wr_en_i = wr_en;
    sim->wr_addr_i = wr_addr;
    sim->wr_data_i = wr_data;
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
