module luna_core_top
  import luna_pkg::*;
#(
    parameter logic [XLEN-1:0] RESET_PC        = 32'h0000_0000,
    parameter logic [XLEN-1:0] HART_ID         = 32'h0000_0000,
    parameter bit              ENABLE_PERF_CSR = 1'b1
) (
    input  logic                  clk_i,
    input  logic                  rst_ni,
    output logic       [XLEN-1:0] i_haddr_o,
    output ahb_trans_e            i_htrans_o,
    output logic       [     2:0] i_hsize_o,
    output logic       [     2:0] i_hburst_o,
    output logic       [     3:0] i_hprot_o,
    output logic                  i_hwrite_o,
    input  logic       [XLEN-1:0] i_hrdata_i,
    input  logic                  i_hready_i,
    input  logic                  i_hresp_i,
    output logic       [XLEN-1:0] d_haddr_o,
    output ahb_trans_e            d_htrans_o,
    output ahb_size_e             d_hsize_o,
    output logic       [     2:0] d_hburst_o,
    output logic       [     3:0] d_hprot_o,
    output logic                  d_hwrite_o,
    output logic       [XLEN-1:0] d_hwdata_o,
    input  logic       [XLEN-1:0] d_hrdata_i,
    input  logic                  d_hready_i,
    input  logic                  d_hresp_i,
    input  logic                  irq_soft_i,
    input  logic                  irq_timer_i,
    input  logic                  irq_ext_i,
    output logic                  wfi_o,
    output logic                  illegal_o
);
  if_id_t                if_id;
  logic    [   XLEN-1:0] pc_next;
  logic                  stall;
  logic                  redirect_valid;
  logic    [   XLEN-1:0] redirect_pc;
  logic    [        3:0] rs1_addr;
  logic    [   XLEN-1:0] rs1_data;
  logic    [        3:0] rs2_addr;
  logic    [   XLEN-1:0] rs2_data;
  logic                  rf_wr_en;
  logic    [        3:0] rf_wr_addr;
  logic    [   XLEN-1:0] rf_wr_data;
  logic                  lsu_req_valid;
  logic                  lsu_req_write;
  lsu_op_e               lsu_op;
  logic    [   XLEN-1:0] lsu_addr;
  logic    [   XLEN-1:0] lsu_wdata;
  logic                  lsu_busy;
  logic                  lsu_resp_valid;
  logic    [   XLEN-1:0] lsu_rdata;
  logic                  lsu_resp_err;
  logic                  lsu_resp_misaligned;
  csr_op_e               csr_op;
  logic    [       11:0] csr_addr;
  logic    [   XLEN-1:0] csr_wdata;
  logic                  csr_we;
  logic    [   XLEN-1:0] csr_rdata;
  logic                  csr_illegal;
  logic                  instr_retire;
  logic                  trap_valid;
  logic    [CAUSE_W-1:0] trap_cause;
  logic    [   XLEN-1:0] trap_val;
  logic                  mret_valid;
  logic    [   XLEN-1:0] trap_target;
  logic    [   XLEN-1:0] mepc;
  logic                  irq_pending;
  logic                  irq_valid;
  logic    [CAUSE_W-1:0] irq_cause;
  logic                  wfi_stall;
  logic                  if_idle;

  luna_if #(
      .RESET_PC(RESET_PC)
  ) u_if (
      .clk_i           (clk_i),
      .rst_ni          (rst_ni),
      .stall_i         (stall),
      .wfi_stall_i     (wfi_stall),
      .redirect_valid_i(redirect_valid),
      .redirect_pc_i   (redirect_pc),
      .idle_o          (if_idle),
      .if_id_o         (if_id),
      .pc_next_o       (pc_next),
      .i_haddr_o       (i_haddr_o),
      .i_htrans_o      (i_htrans_o),
      .i_hsize_o       (i_hsize_o),
      .i_hburst_o      (i_hburst_o),
      .i_hprot_o       (i_hprot_o),
      .i_hwrite_o      (i_hwrite_o),
      .i_hrdata_i      (i_hrdata_i),
      .i_hready_i      (i_hready_i),
      .i_hresp_i       (i_hresp_i)
  );

  luna_regfile u_regfile (
      .clk_i     (clk_i),
      .wr_en_i   (rf_wr_en),
      .wr_addr_i (rf_wr_addr),
      .wr_data_i (rf_wr_data),
      .rs1_addr_i(rs1_addr),
      .rs1_data_o(rs1_data),
      .rs2_addr_i(rs2_addr),
      .rs2_data_o(rs2_data)
  );

  luna_id_ex u_id_ex (
      .if_id_i              (if_id),
      .pc_next_i            (pc_next),
      .rs1_addr_o           (rs1_addr),
      .rs1_data_i           (rs1_data),
      .rs2_addr_o           (rs2_addr),
      .rs2_data_i           (rs2_data),
      .rf_wr_en_o           (rf_wr_en),
      .rf_wr_addr_o         (rf_wr_addr),
      .rf_wr_data_o         (rf_wr_data),
      .redirect_valid_o     (redirect_valid),
      .redirect_pc_o        (redirect_pc),
      .stall_o              (stall),
      .lsu_req_valid_o      (lsu_req_valid),
      .lsu_req_write_o      (lsu_req_write),
      .lsu_op_o             (lsu_op),
      .lsu_addr_o           (lsu_addr),
      .lsu_wdata_o          (lsu_wdata),
      .lsu_busy_i           (lsu_busy),
      .lsu_resp_valid_i     (lsu_resp_valid),
      .lsu_rdata_i          (lsu_rdata),
      .lsu_resp_err_i       (lsu_resp_err),
      .lsu_resp_misaligned_i(lsu_resp_misaligned),
      .csr_op_o             (csr_op),
      .csr_addr_o           (csr_addr),
      .csr_wdata_o          (csr_wdata),
      .csr_we_o             (csr_we),
      .csr_rdata_i          (csr_rdata),
      .csr_illegal_i        (csr_illegal),
      .trap_target_i        (trap_target),
      .mepc_i               (mepc),
      .irq_pending_i        (irq_pending),
      .irq_valid_i          (irq_valid),
      .irq_cause_i          (irq_cause),
      .trap_valid_o         (trap_valid),
      .trap_cause_o         (trap_cause),
      .trap_val_o           (trap_val),
      .mret_valid_o         (mret_valid),
      .wfi_stall_o          (wfi_stall),
      .instr_retire_o       (instr_retire),
      .illegal_o            (illegal_o)
  );

  luna_csr #(
      .HART_ID        (HART_ID),
      .ENABLE_PERF_CSR(ENABLE_PERF_CSR)
  ) u_csr (
      .clk_i         (clk_i),
      .rst_ni        (rst_ni),
      .csr_op_i      (csr_op),
      .csr_addr_i    (csr_addr),
      .csr_wdata_i   (csr_wdata),
      .csr_we_i      (csr_we),
      .instr_retire_i(instr_retire),
      .trap_valid_i  (trap_valid),
      .trap_pc_i     (if_id.pc[XLEN-1:2]),
      .trap_cause_i  (trap_cause),
      .trap_val_i    (trap_val),
      .mret_valid_i  (mret_valid),
      .irq_soft_i    (irq_soft_i),
      .irq_timer_i   (irq_timer_i),
      .irq_ext_i     (irq_ext_i),
      .csr_rdata_o   (csr_rdata),
      .csr_illegal_o (csr_illegal),
      .irq_pending_o (irq_pending),
      .irq_valid_o   (irq_valid),
      .irq_cause_o   (irq_cause),
      .trap_target_o (trap_target),
      .mepc_o        (mepc)
  );

  luna_lsu u_lsu (
      .clk_i            (clk_i),
      .rst_ni           (rst_ni),
      .req_valid_i      (lsu_req_valid),
      .req_write_i      (lsu_req_write),
      .req_op_i         (lsu_op),
      .req_addr_i       (lsu_addr),
      .req_wdata_i      (lsu_wdata),
      .busy_o           (lsu_busy),
      .resp_valid_o     (lsu_resp_valid),
      .resp_rdata_o     (lsu_rdata),
      .resp_err_o       (lsu_resp_err),
      .resp_misaligned_o(lsu_resp_misaligned),
      .haddr_o          (d_haddr_o),
      .htrans_o         (d_htrans_o),
      .hsize_o          (d_hsize_o),
      .hburst_o         (d_hburst_o),
      .hprot_o          (d_hprot_o),
      .hwrite_o         (d_hwrite_o),
      .hwdata_o         (d_hwdata_o),
      .hrdata_i         (d_hrdata_i),
      .hready_i         (d_hready_i),
      .hresp_i          (d_hresp_i)
  );

  assign wfi_o = wfi_stall && if_idle && !lsu_busy;
endmodule
