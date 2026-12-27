module luna_trap
  import luna_pkg::*;
(
    input  logic               valid_i,
    input  logic               if_err_i,
    input  logic               dec_illegal_i,
    input  logic               csr_illegal_i,
    input  logic               is_ecall_i,
    input  logic               is_ebreak_i,
    input  logic               is_mret_i,
    input  logic               is_wfi_i,
    input  logic               branch_misaligned_i,
    input  logic               is_lsu_i,
    input  logic               mem_write_i,
    input  logic               lsu_busy_i,
    input  logic               lsu_resp_valid_i,
    input  logic               lsu_resp_misaligned_i,
    input  logic               lsu_resp_err_i,
    input  logic               irq_pending_i,
    input  logic               irq_valid_i,
    input  logic [CAUSE_W-1:0] irq_cause_i,
    input  logic [   XLEN-1:0] pc_i,
    input  logic [   XLEN-1:0] instr_i,
    input  logic [   XLEN-1:0] branch_target_i,
    input  logic [   XLEN-1:0] lsu_addr_i,
    output logic               trap_valid_o,
    output logic [CAUSE_W-1:0] trap_cause_o,
    output logic [   XLEN-1:0] trap_val_o,
    output logic               mret_valid_o,
    output logic               wfi_stall_o
);
  logic irq_taken;

  assign wfi_stall_o = valid_i && !if_err_i && !dec_illegal_i && is_wfi_i && !irq_pending_i;
  assign irq_taken   = valid_i && irq_valid_i && !is_wfi_i && !lsu_busy_i && !lsu_resp_valid_i;

  always_comb begin
    trap_valid_o = 1'b0;
    trap_cause_o = CAUSE_INSTR_MISALIGNED;
    trap_val_o   = '0;

    if (irq_taken) begin
      trap_valid_o = 1'b1;
      trap_cause_o = irq_cause_i;
    end else if (valid_i) begin
      if (if_err_i) begin
        trap_valid_o = 1'b1;
        trap_cause_o = CAUSE_INSTR_ACCESS_FAULT;
        trap_val_o   = pc_i;
      end else begin
        unique case (1'b1)
          dec_illegal_i || csr_illegal_i: begin
            trap_valid_o = 1'b1;
            trap_cause_o = CAUSE_ILLEGAL_INSTR;
            trap_val_o   = instr_i;
          end
          is_ecall_i: begin
            trap_valid_o = 1'b1;
            trap_cause_o = CAUSE_ECALL_M;
            trap_val_o   = '0;
          end
          is_ebreak_i: begin
            trap_valid_o = 1'b1;
            trap_cause_o = CAUSE_BREAKPOINT;
            trap_val_o   = pc_i;
          end
          branch_misaligned_i: begin
            trap_valid_o = 1'b1;
            trap_cause_o = CAUSE_INSTR_MISALIGNED;
            trap_val_o   = branch_target_i;
          end
          is_lsu_i && lsu_resp_valid_i && lsu_resp_misaligned_i: begin
            trap_valid_o = 1'b1;
            trap_cause_o = mem_write_i ? CAUSE_STORE_MISALIGNED : CAUSE_LOAD_MISALIGNED;
            trap_val_o   = lsu_addr_i;
          end
          is_lsu_i && lsu_resp_valid_i && lsu_resp_err_i: begin
            trap_valid_o = 1'b1;
            trap_cause_o = mem_write_i ? CAUSE_STORE_ACCESS_FAULT : CAUSE_LOAD_ACCESS_FAULT;
            trap_val_o   = lsu_addr_i;
          end
          default: ;
        endcase
      end
    end
  end

  assign mret_valid_o = valid_i && !trap_valid_o && !if_err_i && !dec_illegal_i && is_mret_i;
endmodule
