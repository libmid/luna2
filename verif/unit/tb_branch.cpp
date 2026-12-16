#include "Vluna_branch.h"
#include "tb_sim.h"
#include <cstdint>
#include <cstdio>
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

static void check(Sim<Vluna_branch> &sim, uint32_t rs1_data, uint32_t rs2_data,
                  uint8_t br_op) {
  sim->rs1_data_i = rs1_data;
  sim->rs2_data_i = rs2_data;
  sim->br_op_i = br_op;
  sim.eval_dump();

  uint8_t exp = expected_taken(rs1_data, rs2_data, br_op) ? 1u : 0u;
  if (sim->taken_o != exp) {
    sim.fail("[FAIL] op=%u rs1=0x%08x rs2=0x%08x got=%u exp=%u", br_op,
             rs1_data, rs2_data, sim->taken_o, exp);
  }
}

int main(int argc, char **argv) {
  Sim<Vluna_branch> sim(argc, argv, "build/branch/branch.vcd");

  const uint32_t vals[] = {0x00000000u, 0x00000001u, 0xffffffffu, 0x7fffffffu,
                           0x80000000u, 0x55555555u, 0xaaaaaaaau};

  for (uint8_t br_op = 0; br_op < 8; br_op++) {
    for (uint32_t rs1_data : vals) {
      for (uint32_t rs2_data : vals) {
        check(sim, rs1_data, rs2_data, br_op);
      }
    }
  }

  std::mt19937 rng(1);
  for (int i = 0; i < 10000; i++) {
    uint32_t rs1_data = rng();
    uint32_t rs2_data = rng();
    uint8_t br_op = static_cast<uint8_t>(rng() & 0x7u);
    check(sim, rs1_data, rs2_data, br_op);
  }

  return 0;
}
