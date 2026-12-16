module luna_id_ex
  import luna_pkg::*;
(
    input  if_id_t            if_id_i,
    output logic   [     3:0] rs1_addr_o,
    input  logic   [XLEN-1:0] rs1_data_i,
    output logic   [     3:0] rs2_addr_o,
    input  logic   [XLEN-1:0] rs2_data_i,
    output logic              rf_wr_en_o,
    output logic   [     3:0] rf_wr_addr_o,
    output logic   [XLEN-1:0] rf_wr_data_o,
    output logic              redirect_valid_o,
    output logic   [XLEN-1:0] redirect_pc_o,
    output logic              illegal_o
);
  logic       [     3:0] rd_addr;
  logic       [XLEN-1:0] imm;
  alu_op_e               alu_op;
  alu_src_a_e            alu_src_a;
  alu_src_b_e            alu_src_b;
  br_op_e                dec_br_op;
  logic                  is_branch;
  logic                  is_jump;
  logic                  is_jalr;
  wb_sel_e               wb_sel;
  logic                  dec_rf_wr_en;
  logic                  dec_illegal;

  logic                  exec_valid;
  logic       [XLEN-1:0] alu_a;
  logic       [XLEN-1:0] alu_b;
  logic       [XLEN-1:0] alu_out;
  br_op_e                eff_br_op;
  logic                  br_taken;

  luna_decoder u_decoder (
      .instr_i    (if_id_i.instr),
      .opcode_o   (),
      .rd_addr_o  (rd_addr),
      .rs1_addr_o (rs1_addr_o),
      .rs2_addr_o (rs2_addr_o),
      .funct3_o   (),
      .funct7_o   (),
      .imm_type_o (),
      .imm_o      (imm),
      .alu_op_o   (alu_op),
      .alu_src_a_o(alu_src_a),
      .alu_src_b_o(alu_src_b),
      .br_op_o    (dec_br_op),
      .is_branch_o(is_branch),
      .is_jump_o  (is_jump),
      .is_jalr_o  (is_jalr),
      .lsu_op_o   (),
      .mem_read_o (),
      .mem_write_o(),
      .wb_sel_o   (wb_sel),
      .rf_wr_en_o (dec_rf_wr_en),
      .illegal_o  (dec_illegal)
  );

  assign exec_valid = if_id_i.valid && !if_id_i.err && !dec_illegal;

  always_comb begin
    alu_a = '0;
    alu_b = '0;
    if (exec_valid) begin
      case (alu_src_a)
        ALU_A_RS1:  alu_a = rs1_data_i;
        ALU_A_PC:   alu_a = if_id_i.pc;
        ALU_A_ZERO: alu_a = '0;
        default:    alu_a = '0;
      endcase
      case (alu_src_b)
        ALU_B_RS2: alu_b = rs2_data_i;
        ALU_B_IMM: alu_b = imm;
        default:   alu_b = '0;
      endcase
    end
  end

  luna_alu u_alu (
      .a_i  (alu_a),
      .b_i  (alu_b),
      .op_i (alu_op),
      .out_o(alu_out)
  );

  assign eff_br_op = exec_valid ? dec_br_op : BR_NONE;

  luna_branch u_branch (
      .rs1_data_i(rs1_data_i),
      .rs2_data_i(rs2_data_i),
      .br_op_i   (eff_br_op),
      .taken_o   (br_taken)
  );

  assign redirect_valid_o = exec_valid && ((is_branch && br_taken) || is_jump);
  assign redirect_pc_o    = is_jalr ? {alu_out[XLEN-1:1], 1'b0} : alu_out;

  always_comb begin
    case (wb_sel)
      WB_ALU:  rf_wr_data_o = alu_out;
      WB_PC4:  rf_wr_data_o = if_id_i.pc + 32'd4;
      default: rf_wr_data_o = '0;
    endcase
  end

  assign rf_wr_en_o   = exec_valid && dec_rf_wr_en;
  assign rf_wr_addr_o = rd_addr;
  assign illegal_o    = if_id_i.valid && !if_id_i.err && dec_illegal;
endmodule
