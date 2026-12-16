module luna_id_ex
  import luna_pkg::*;
(
    input  if_id_t            if_id,
    output logic   [     3:0] rs1_addr,
    input  logic   [XLEN-1:0] rs1_data,
    output logic   [     3:0] rs2_addr,
    input  logic   [XLEN-1:0] rs2_data,
    output logic              rf_wr_en,
    output logic   [     3:0] rf_wr_addr,
    output logic   [XLEN-1:0] rf_wr_data,
    output logic              redirect_valid,
    output logic   [XLEN-1:0] redirect_pc,
    output logic              illegal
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
      .instr    (if_id.instr),
      .opcode   (),
      .rd_addr  (rd_addr),
      .rs1_addr (rs1_addr),
      .rs2_addr (rs2_addr),
      .funct3   (),
      .funct7   (),
      .imm_type (),
      .imm      (imm),
      .alu_op   (alu_op),
      .alu_src_a(alu_src_a),
      .alu_src_b(alu_src_b),
      .br_op    (dec_br_op),
      .is_branch(is_branch),
      .is_jump  (is_jump),
      .is_jalr  (is_jalr),
      .lsu_op   (),
      .mem_read (),
      .mem_write(),
      .wb_sel   (wb_sel),
      .rf_wr_en (dec_rf_wr_en),
      .illegal  (dec_illegal)
  );

  assign exec_valid = if_id.valid && !if_id.err && !dec_illegal;

  always_comb begin
    alu_a = '0;
    alu_b = '0;
    if (exec_valid) begin
      case (alu_src_a)
        ALU_A_RS1:  alu_a = rs1_data;
        ALU_A_PC:   alu_a = if_id.pc;
        ALU_A_ZERO: alu_a = '0;
        default:    alu_a = '0;
      endcase
      case (alu_src_b)
        ALU_B_RS2: alu_b = rs2_data;
        ALU_B_IMM: alu_b = imm;
        default:   alu_b = '0;
      endcase
    end
  end

  luna_alu u_alu (
      .a  (alu_a),
      .b  (alu_b),
      .op (alu_op),
      .out(alu_out)
  );

  assign eff_br_op = exec_valid ? dec_br_op : BR_NONE;

  luna_branch u_branch (
      .rs1_data(rs1_data),
      .rs2_data(rs2_data),
      .br_op   (eff_br_op),
      .taken   (br_taken)
  );

  assign redirect_valid = exec_valid && ((is_branch && br_taken) || is_jump);
  assign redirect_pc    = is_jalr ? {alu_out[XLEN-1:1], 1'b0} : alu_out;

  always_comb begin
    case (wb_sel)
      WB_ALU:  rf_wr_data = alu_out;
      WB_PC4:  rf_wr_data = if_id.pc + 32'd4;
      default: rf_wr_data = '0;
    endcase
  end

  assign rf_wr_en   = exec_valid && dec_rf_wr_en;
  assign rf_wr_addr = rd_addr;
  assign illegal    = if_id.valid && !if_id.err && dec_illegal;
endmodule
