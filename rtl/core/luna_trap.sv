module luna_trap
  import luna_pkg::*;
(
    input  logic            valid_i,
    input  logic            if_err_i,
    input  logic            dec_illegal_i,
    input  logic            csr_illegal_i,
    input  logic            is_ecall_i,
    input  logic            is_ebreak_i,
    input  logic            is_mret_i,
    input  logic            branch_misaligned_i,
    input  logic            is_lsu_i,
    input  logic            mem_write_i,
    input  logic            lsu_resp_valid_i,
    input  logic            lsu_resp_misaligned_i,
    input  logic            lsu_resp_err_i,
    output logic            trap_valid_o,
    output logic [XLEN-1:0] trap_cause_o,
    output logic            mret_valid_o
);
  always_comb begin
    trap_valid_o = 1'b0;
    trap_cause_o = CAUSE_INSTR_MISALIGNED;

    if (valid_i) begin
      if (if_err_i) begin
        trap_valid_o = 1'b1;
        trap_cause_o = CAUSE_INSTR_ACCESS_FAULT;
      end else if (dec_illegal_i || csr_illegal_i) begin
        trap_valid_o = 1'b1;
        trap_cause_o = CAUSE_ILLEGAL_INSTR;
      end else if (is_ecall_i) begin
        trap_valid_o = 1'b1;
        trap_cause_o = CAUSE_ECALL_M;
      end else if (is_ebreak_i) begin
        trap_valid_o = 1'b1;
        trap_cause_o = CAUSE_BREAKPOINT;
      end else if (branch_misaligned_i) begin
        trap_valid_o = 1'b1;
        trap_cause_o = CAUSE_INSTR_MISALIGNED;
      end else if (is_lsu_i && lsu_resp_valid_i && lsu_resp_misaligned_i) begin
        trap_valid_o = 1'b1;
        trap_cause_o = mem_write_i ? CAUSE_STORE_MISALIGNED : CAUSE_LOAD_MISALIGNED;
      end else if (is_lsu_i && lsu_resp_valid_i && lsu_resp_err_i) begin
        trap_valid_o = 1'b1;
        trap_cause_o = mem_write_i ? CAUSE_STORE_ACCESS_FAULT : CAUSE_LOAD_ACCESS_FAULT;
      end
    end
  end

  assign mret_valid_o = valid_i && !if_err_i && !dec_illegal_i && is_mret_i;
endmodule
