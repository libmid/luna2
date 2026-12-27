module luna_id_ex
  import luna_pkg::*;
(
    input  if_id_t                if_id_i,
    input  logic    [   XLEN-1:0] pc_next_i,
    output logic    [        3:0] rs1_addr_o,
    input  logic    [   XLEN-1:0] rs1_data_i,
    output logic    [        3:0] rs2_addr_o,
    input  logic    [   XLEN-1:0] rs2_data_i,
    output logic                  rf_wr_en_o,
    output logic    [        3:0] rf_wr_addr_o,
    output logic    [   XLEN-1:0] rf_wr_data_o,
    output logic                  redirect_valid_o,
    output logic    [   XLEN-1:0] redirect_pc_o,
    output logic                  stall_o,
    output logic                  lsu_req_valid_o,
    output logic                  lsu_req_write_o,
    output lsu_op_e               lsu_op_o,
    output logic    [   XLEN-1:0] lsu_addr_o,
    output logic    [   XLEN-1:0] lsu_wdata_o,
    input  logic                  lsu_busy_i,
    input  logic                  lsu_resp_valid_i,
    input  logic    [   XLEN-1:0] lsu_rdata_i,
    input  logic                  lsu_resp_err_i,
    input  logic                  lsu_resp_misaligned_i,
    output csr_op_e               csr_op_o,
    output logic    [       11:0] csr_addr_o,
    output logic    [   XLEN-1:0] csr_wdata_o,
    output logic                  csr_we_o,
    input  logic    [   XLEN-1:0] csr_rdata_i,
    input  logic                  csr_illegal_i,
    input  logic    [   XLEN-1:0] trap_target_i,
    input  logic    [   XLEN-1:0] mepc_i,
    input  logic                  irq_pending_i,
    input  logic                  irq_valid_i,
    input  logic    [CAUSE_W-1:0] irq_cause_i,
    output logic                  trap_valid_o,
    output logic    [CAUSE_W-1:0] trap_cause_o,
    output logic    [   XLEN-1:0] trap_val_o,
    output logic                  mret_valid_o,
    output logic                  wfi_stall_o,
    output logic                  instr_retire_o,
    output logic                  illegal_o
);
  logic       [     3:0] rd_addr;
  logic       [XLEN-1:0] imm;
  alu_op_e               alu_op;
  alu_src_a_e            alu_src_a;
  alu_src_b_e            alu_src_b;
  br_op_e                dec_br_op;
  /* verilator lint_off UNUSEDSIGNAL */
  logic                  is_branch;
  /* verilator lint_on UNUSEDSIGNAL */
  logic                  is_jump;
  logic                  is_jalr;
  lsu_op_e               lsu_op;
  logic                  mem_read;
  logic                  mem_write;
  wb_sel_e               wb_sel;
  logic                  dec_rf_wr_en;
  csr_op_e               dec_csr_op;
  logic                  csr_use_imm;
  logic       [    11:0] dec_csr_addr;
  logic       [     4:0] csr_zimm;
  logic                  is_ecall;
  logic                  is_ebreak;
  logic                  is_mret;
  logic                  is_wfi;
  logic                  dec_illegal;

  logic                  exec_valid;
  logic                  is_lsu;
  logic                  wfi_stall;
  logic       [XLEN-1:0] alu_a;
  logic       [XLEN-1:0] alu_b;
  logic       [XLEN-1:0] alu_out;
  logic                  br_taken;
  logic                  branch_jump_taken;
  logic       [XLEN-1:0] branch_target;
  logic       [     1:0] target_low_raw;
  logic       [     1:0] target_low;
  logic       [     1:0] lsu_addr_low;
  logic                  branch_misaligned;

  luna_decoder u_decoder (
      .instr_i      (if_id_i.instr),
      .opcode_o     (),
      .rd_addr_o    (rd_addr),
      .rs1_addr_o   (rs1_addr_o),
      .rs2_addr_o   (rs2_addr_o),
      .funct3_o     (),
      .funct7_o     (),
      .imm_type_o   (),
      .imm_o        (imm),
      .alu_op_o     (alu_op),
      .alu_src_a_o  (alu_src_a),
      .alu_src_b_o  (alu_src_b),
      .br_op_o      (dec_br_op),
      .is_branch_o  (is_branch),
      .is_jump_o    (is_jump),
      .is_jalr_o    (is_jalr),
      .lsu_op_o     (lsu_op),
      .mem_read_o   (mem_read),
      .mem_write_o  (mem_write),
      .wb_sel_o     (wb_sel),
      .rf_wr_en_o   (dec_rf_wr_en),
      .csr_op_o     (dec_csr_op),
      .csr_use_imm_o(csr_use_imm),
      .csr_addr_o   (dec_csr_addr),
      .csr_zimm_o   (csr_zimm),
      .is_ecall_o   (is_ecall),
      .is_ebreak_o  (is_ebreak),
      .is_mret_o    (is_mret),
      .is_wfi_o     (is_wfi),
      .illegal_o    (dec_illegal)
  );

  assign exec_valid = if_id_i.valid && !if_id_i.err && !dec_illegal;
  assign is_lsu     = exec_valid && (mem_read || mem_write);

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

  luna_branch u_branch (
      .rs1_data_i(rs1_data_i),
      .rs2_data_i(rs2_data_i),
      .br_op_i   (dec_br_op),
      .taken_o   (br_taken)
  );

  assign branch_jump_taken = exec_valid && (br_taken || is_jump);
  assign branch_target     = is_jalr ? {alu_out[XLEN-1:1], 1'b0} : alu_out;
  assign target_low_raw    = (is_jalr ? rs1_data_i[1:0] : if_id_i.pc[1:0]) + imm[1:0];
  assign target_low        = is_jalr ? {target_low_raw[1], 1'b0} : target_low_raw;
  assign branch_misaligned = branch_jump_taken && (target_low != 2'b00);

  luna_trap u_trap (
      .valid_i              (if_id_i.valid),
      .if_err_i             (if_id_i.err),
      .dec_illegal_i        (dec_illegal),
      .csr_illegal_i        (csr_illegal_i),
      .is_ecall_i           (is_ecall),
      .is_ebreak_i          (is_ebreak),
      .is_mret_i            (is_mret),
      .is_wfi_i             (is_wfi),
      .branch_misaligned_i  (branch_misaligned),
      .is_lsu_i             (is_lsu),
      .mem_write_i          (mem_write),
      .lsu_busy_i           (lsu_busy_i),
      .lsu_resp_valid_i     (lsu_resp_valid_i),
      .lsu_resp_misaligned_i(lsu_resp_misaligned_i),
      .lsu_resp_err_i       (lsu_resp_err_i),
      .irq_pending_i        (irq_pending_i),
      .irq_valid_i          (irq_valid_i),
      .irq_cause_i          (irq_cause_i),
      .pc_i                 (if_id_i.pc),
      .instr_i              (if_id_i.instr),
      .branch_target_i      (branch_target),
      .lsu_addr_i           (alu_out),
      .trap_valid_o         (trap_valid_o),
      .trap_cause_o         (trap_cause_o),
      .trap_val_o           (trap_val_o),
      .mret_valid_o         (mret_valid_o),
      .wfi_stall_o          (wfi_stall)
  );

  assign redirect_valid_o = trap_valid_o || mret_valid_o || branch_jump_taken;
  assign redirect_pc_o = trap_valid_o ? trap_target_i : (mret_valid_o ? mepc_i : branch_target);

  assign stall_o = (is_lsu && !lsu_resp_valid_i) || wfi_stall;
  assign lsu_req_valid_o = is_lsu && !irq_valid_i;
  assign lsu_req_write_o = mem_write;
  assign lsu_op_o = lsu_op;
  assign lsu_addr_low = rs1_data_i[1:0] + imm[1:0];
  assign lsu_addr_o = {alu_out[XLEN-1:2], lsu_addr_low};
  assign lsu_wdata_o = rs2_data_i;

  assign csr_op_o = exec_valid ? dec_csr_op : CSR_NONE;
  assign csr_addr_o = dec_csr_addr;
  assign csr_wdata_o = csr_use_imm ? {27'b0, csr_zimm} : rs1_data_i;
  assign csr_we_o    = (dec_csr_op == CSR_RW) || (csr_use_imm ? (csr_zimm != 5'd0) : (rs1_addr_o != 4'd0));

  always_comb begin
    case (wb_sel)
      WB_ALU:  rf_wr_data_o = alu_out;
      WB_LSU:  rf_wr_data_o = lsu_rdata_i;
      WB_PC4:  rf_wr_data_o = pc_next_i;
      WB_CSR:  rf_wr_data_o = csr_rdata_i;
      default: rf_wr_data_o = '0;
    endcase
  end

  assign rf_wr_en_o = exec_valid && dec_rf_wr_en && !trap_valid_o && (!is_lsu || lsu_resp_valid_i);
  assign rf_wr_addr_o = rd_addr;
  assign wfi_stall_o = wfi_stall;
  assign instr_retire_o = exec_valid && !trap_valid_o && !wfi_stall && (!is_lsu || lsu_resp_valid_i);
  assign illegal_o = if_id_i.valid && !if_id_i.err && !trap_cause_o[CAUSE_W-1] && (dec_illegal || csr_illegal_i);
endmodule
