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
  uint8_t funct7 = static_cast<uint8_t>((instr >> 25) & 0x7fu);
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
    use_rd = true;
    use_rs1 = true;
    op_illegal = (funct3 != 0);
    break;
  case 0x03:
    use_rd = true;
    use_rs1 = true;
    op_illegal = (funct3 == 3 || funct3 == 6 || funct3 == 7);
    break;
  case 0x13:
    use_rd = true;
    use_rs1 = true;
    if (funct3 == 1) {
      op_illegal = (funct7 != 0x00u);
    } else if (funct3 == 5) {
      op_illegal = (funct7 != 0x00u && funct7 != 0x20u);
    }
    break;
  case 0x63:
    use_rs1 = true;
    use_rs2 = true;
    op_illegal = (funct3 == 2 || funct3 == 3);
    break;
  case 0x23:
    use_rs1 = true;
    use_rs2 = true;
    op_illegal = (funct3 > 2);
    break;
  case 0x33:
    use_rd = true;
    use_rs1 = true;
    use_rs2 = true;
    if (funct3 == 0 || funct3 == 5) {
      op_illegal = (funct7 != 0x00u && funct7 != 0x20u);
    } else {
      op_illegal = (funct7 != 0x00u);
    }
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

static uint8_t expected_imm_type(uint32_t instr) {
  uint8_t opcode = static_cast<uint8_t>(instr & 0x7fu);
  switch (opcode) {
  case 0x37:
  case 0x17:
    return 4;
  case 0x6f:
    return 5;
  case 0x67:
  case 0x03:
  case 0x13:
    return 1;
  case 0x63:
    return 3;
  case 0x23:
    return 2;
  default:
    return 0;
  }
}

static uint32_t expected_imm(uint32_t instr, uint8_t imm_type) {
  int32_t sinstr = static_cast<int32_t>(instr);
  switch (imm_type) {
  case 1:
    return static_cast<uint32_t>(sinstr >> 20);
  case 2: {
    uint32_t imm = ((instr >> 25) << 5) | ((instr >> 7) & 0x1fu);
    if (instr & 0x80000000u) {
      imm |= 0xfffff000u;
    }
    return imm;
  }
  case 3: {
    uint32_t imm = (((instr >> 31) & 1u) << 12) | (((instr >> 7) & 1u) << 11) |
                   (((instr >> 25) & 0x3fu) << 5) |
                   (((instr >> 8) & 0xfu) << 1);
    if (instr & 0x80000000u) {
      imm |= 0xffffe000u;
    }
    return imm;
  }
  case 4:
    return instr & 0xfffff000u;
  case 5: {
    uint32_t imm =
        (((instr >> 31) & 1u) << 20) | (((instr >> 12) & 0xffu) << 12) |
        (((instr >> 20) & 1u) << 11) | (((instr >> 21) & 0x3ffu) << 1);
    if (instr & 0x80000000u) {
      imm |= 0xffe00000u;
    }
    return imm;
  }
  default:
    return 0u;
  }
}

static uint8_t expected_alu_op(uint32_t instr) {
  uint8_t opcode = static_cast<uint8_t>(instr & 0x7fu);
  uint8_t funct3 = static_cast<uint8_t>((instr >> 12) & 0x7u);
  uint8_t funct7 = static_cast<uint8_t>((instr >> 25) & 0x7fu);
  if (opcode == 0x13) {
    switch (funct3) {
    case 0:
      return 0;
    case 1:
      return 2;
    case 2:
      return 3;
    case 3:
      return 4;
    case 4:
      return 5;
    case 5:
      return (funct7 == 0x20u) ? 7 : 6;
    case 6:
      return 8;
    case 7:
      return 9;
    default:
      return 0;
    }
  }
  if (opcode == 0x33) {
    switch (funct3) {
    case 0:
      return (funct7 == 0x20u) ? 1 : 0;
    case 1:
      return 2;
    case 2:
      return 3;
    case 3:
      return 4;
    case 4:
      return 5;
    case 5:
      return (funct7 == 0x20u) ? 7 : 6;
    case 6:
      return 8;
    case 7:
      return 9;
    default:
      return 0;
    }
  }
  return 0;
}

static uint8_t expected_alu_src_a(uint32_t instr) {
  uint8_t opcode = static_cast<uint8_t>(instr & 0x7fu);
  if (opcode == 0x37) {
    return 2;
  }
  if (opcode == 0x17 || opcode == 0x6f || opcode == 0x63) {
    return 1;
  }
  return 0;
}

static uint8_t expected_alu_src_b(uint32_t instr) {
  uint8_t opcode = static_cast<uint8_t>(instr & 0x7fu);
  return (opcode == 0x33) ? 0 : 1;
}

static uint8_t expected_br_op(uint32_t instr) {
  uint8_t opcode = static_cast<uint8_t>(instr & 0x7fu);
  uint8_t funct3 = static_cast<uint8_t>((instr >> 12) & 0x7u);
  if (opcode != 0x63) {
    return 0;
  }
  switch (funct3) {
  case 0:
    return 1;
  case 1:
    return 2;
  case 4:
    return 3;
  case 5:
    return 4;
  case 6:
    return 5;
  case 7:
    return 6;
  default:
    return 0;
  }
}

static uint8_t expected_lsu_op(uint32_t instr) {
  uint8_t opcode = static_cast<uint8_t>(instr & 0x7fu);
  uint8_t funct3 = static_cast<uint8_t>((instr >> 12) & 0x7u);
  if (opcode == 0x03) {
    switch (funct3) {
    case 0:
      return 1;
    case 1:
      return 2;
    case 2:
      return 3;
    case 4:
      return 4;
    case 5:
      return 5;
    default:
      return 0;
    }
  }
  if (opcode == 0x23) {
    switch (funct3) {
    case 0:
      return 1;
    case 1:
      return 2;
    case 2:
      return 3;
    default:
      return 0;
    }
  }
  return 0;
}

static uint8_t expected_wb_sel(uint32_t instr) {
  uint8_t opcode = static_cast<uint8_t>(instr & 0x7fu);
  if (opcode == 0x03) {
    return 1;
  }
  if (opcode == 0x6f || opcode == 0x67) {
    return 2;
  }
  return 0;
}

static bool expected_use_rd(uint8_t opcode) {
  switch (opcode) {
  case 0x37:
  case 0x17:
  case 0x6f:
  case 0x67:
  case 0x03:
  case 0x13:
  case 0x33:
    return true;
  default:
    return false;
  }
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
  uint8_t exp_imm_type = expected_imm_type(instr);
  uint32_t exp_imm = expected_imm(instr, exp_imm_type);
  uint8_t exp_alu_op = expected_alu_op(instr);
  uint8_t exp_alu_src_a = expected_alu_src_a(instr);
  uint8_t exp_alu_src_b = expected_alu_src_b(instr);
  uint8_t exp_br_op = expected_br_op(instr);
  uint8_t exp_is_branch = (exp_opcode == 0x63) ? 1u : 0u;
  uint8_t exp_is_jump = (exp_opcode == 0x6f || exp_opcode == 0x67) ? 1u : 0u;
  uint8_t exp_is_jalr = (exp_opcode == 0x67) ? 1u : 0u;
  uint8_t exp_lsu_op = expected_lsu_op(instr);
  uint8_t exp_wb_sel = expected_wb_sel(instr);
  uint8_t exp_illegal = expected_illegal(instr) ? 1u : 0u;
  uint8_t exp_mem_read = (!exp_illegal && exp_opcode == 0x03) ? 1u : 0u;
  uint8_t exp_mem_write = (!exp_illegal && exp_opcode == 0x23) ? 1u : 0u;
  uint8_t exp_rf_wr_en =
      (!exp_illegal && expected_use_rd(exp_opcode)) ? 1u : 0u;

  if (dut->opcode != exp_opcode || dut->rd_addr != exp_rd ||
      dut->rs1_addr != exp_rs1 || dut->rs2_addr != exp_rs2 ||
      dut->funct3 != exp_funct3 || dut->funct7 != exp_funct7 ||
      dut->imm_type != exp_imm_type || dut->imm != exp_imm ||
      dut->illegal != exp_illegal || dut->rf_wr_en != exp_rf_wr_en ||
      dut->mem_read != exp_mem_read || dut->mem_write != exp_mem_write ||
      (!exp_illegal &&
       (dut->alu_op != exp_alu_op || dut->alu_src_a != exp_alu_src_a ||
        dut->alu_src_b != exp_alu_src_b || dut->br_op != exp_br_op ||
        dut->is_branch != exp_is_branch || dut->is_jump != exp_is_jump ||
        dut->is_jalr != exp_is_jalr || dut->lsu_op != exp_lsu_op ||
        dut->wb_sel != exp_wb_sel))) {
    std::fprintf(stderr,
                 "[FAIL] instr=0x%08x ill=%u(exp %u) rf_we=%u(exp %u) "
                 "mr=%u(exp %u) mw=%u(exp %u) lsu=%u(exp %u) wb=%u(exp %u)\n",
                 instr, dut->illegal, exp_illegal, dut->rf_wr_en, exp_rf_wr_en,
                 dut->mem_read, exp_mem_read, dut->mem_write, exp_mem_write,
                 dut->lsu_op, exp_lsu_op, dut->wb_sel, exp_wb_sel);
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

  // TODO: This is getting out of hand. Think of something better.
  const uint32_t directed[] = {
      0x123450b7u, 0x89abc117u, 0x010001efu, 0x004100e7u, 0x00208463u,
      0x00812183u, 0x00312223u, 0x00510113u, 0x403100b3u, 0x0ff0000fu,
      0x00000073u, 0x00100073u, 0xfffff0b7u, 0xfffff117u, 0xfffff1efu,
      0x000008b7u, 0x00000817u, 0x0000086fu, 0x000800e7u, 0x000008e7u,
      0x00080063u, 0x01000063u, 0x00080023u, 0x01000023u, 0x000800b3u,
      0x010000b3u, 0x000008b3u, 0x0000100fu, 0x00200073u, 0x00000000u,
      0xffffffffu, 0x55555555u, 0xfff10113u, 0xfe312fa3u, 0xfe208ee3u,
      0x800000b7u, 0xffdff0efu, 0x00112113u, 0x00113113u, 0x00f14113u,
      0x00f16113u, 0x00f17113u, 0x00411113u, 0x00415113u, 0x40415113u,
      0x40411113u, 0x02415113u, 0x003100b3u, 0x003110b3u, 0x003120b3u,
      0x003130b3u, 0x003140b3u, 0x003150b3u, 0x403150b3u, 0x003160b3u,
      0x003170b3u, 0x023100b3u, 0x00209463u, 0x0020c463u, 0x0020d463u,
      0x0020e463u, 0x0020f463u, 0x0020a463u, 0x0020b463u, 0x004110e7u,
      0x00810183u, 0x00811183u, 0x00814183u, 0x00815183u, 0x00813183u,
      0x00816183u, 0x00817183u, 0x00310223u, 0x00311223u, 0x00313223u,
      0x00314223u,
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
