module luna_if
  import luna_pkg::*;
#(
    parameter logic [XLEN-1:0] RESET_PC = 32'h0000_0000
) (
    input  logic                  clk_i,
    input  logic                  rst_ni,
    input  logic                  stall_i,
    input  logic                  wfi_stall_i,
    input  logic                  redirect_valid_i,
    input  logic       [XLEN-1:0] redirect_pc_i,
    output logic                  idle_o,
    output if_id_t                if_id_o,
    output logic       [XLEN-1:0] pc_next_o,
    output logic       [XLEN-1:0] i_haddr_o,
    output ahb_trans_e            i_htrans_o,
    output logic       [     2:0] i_hsize_o,
    output logic       [     2:0] i_hburst_o,
    output logic       [     3:0] i_hprot_o,
    output logic                  i_hwrite_o,
    input  logic       [XLEN-1:0] i_hrdata_i,
    input  logic                  i_hready_i,
    input  logic                  i_hresp_i
);
  // NOTE: Annotations for future me
  // Case 1: Redirect (redirect_valid_i = 1, req_ready = 1, target = X)
  //   T  : if_id(BR) req_addr(X)     fetch_pc(old) resp_pc(old) Addr(old) Data(old)  -> flush
  //   T+1: if_id(-)  req_addr(X+4)   fetch_pc(X+4) resp_pc(X)   Addr(X)   Data(kill) -> stall 1
  //   T+2: if_id(-)  req_addr(X+8)   fetch_pc(X+8) resp_pc(X)   Addr(X+4) Data(X)    -> stall 2
  //   T+3: if_id(X)  req_addr(X+12)  fetch_pc(X+12) resp_pc(X+4) Addr(X+8) Data(X+4)
  logic [XLEN-1:0] fetch_pc_q;
  logic [XLEN-1:0] resp_pc_q;

  // Can't clock fields of a packed struct differently
  // if_id_t is broken into its components and combined at the end
  logic            if_id_valid_q;
  logic [XLEN-1:0] if_id_pc_q;
  logic [XLEN-1:0] if_id_instr_q;
  logic            if_id_err_q;

  logic            req_valid;
  logic [XLEN-1:0] req_addr;
  logic [XLEN-1:0] req_addr_next;
  logic            req_ready;
  logic            resp_valid;
  logic [XLEN-1:0] resp_data;
  logic            resp_err;
  logic            resp_ready;

  assign req_valid     = !wfi_stall_i;
  assign req_addr      = redirect_valid_i ? redirect_pc_i : fetch_pc_q;
  assign req_addr_next = req_addr + 32'd4;
  assign resp_ready    = !stall_i && !redirect_valid_i;

  luna_ahb_if_master u_ahb_if (
      .clk_i       (clk_i),
      .rst_ni      (rst_ni),
      .req_valid_i (req_valid),
      .req_addr_i  (req_addr),
      .req_ready_o (req_ready),
      .flush_i     (redirect_valid_i),
      .flush_req_i (redirect_valid_i && !wfi_stall_i),
      .resp_valid_o(resp_valid),
      .resp_data_o (resp_data),
      .resp_err_o  (resp_err),
      .resp_ready_i(resp_ready),
      .idle_o      (idle_o),
      .haddr_o     (i_haddr_o),
      .htrans_o    (i_htrans_o),
      .hsize_o     (i_hsize_o),
      .hburst_o    (i_hburst_o),
      .hprot_o     (i_hprot_o),
      .hwrite_o    (i_hwrite_o),
      .hrdata_i    (i_hrdata_i),
      .hready_i    (i_hready_i),
      .hresp_i     (i_hresp_i)
  );

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      fetch_pc_q    <= RESET_PC;
      resp_pc_q     <= RESET_PC;
      if_id_valid_q <= 1'b0;
    end else begin
      if (req_valid && req_ready) begin
        fetch_pc_q <= req_addr_next;
      end else if (redirect_valid_i) begin
        fetch_pc_q <= redirect_pc_i;
      end

      if (redirect_valid_i) begin
        resp_pc_q     <= redirect_pc_i;
        if_id_valid_q <= 1'b0;
      end else begin
        if (resp_valid && resp_ready) begin
          resp_pc_q <= resp_pc_q + 32'd4;
        end
        if (!stall_i) begin
          if_id_valid_q <= resp_valid;
        end
      end
    end
  end

  always_ff @(posedge clk_i) begin
    // We only need to hold in case of stall_i (lsu & wfi wtall).
    // For redirect (redirect_valid_i = 1) and i-bus stall (resp_valid = 0),
    // we hold for better power gating not correctness.
    if (!redirect_valid_i && !stall_i && resp_valid) begin
      if_id_pc_q    <= resp_pc_q;
      if_id_instr_q <= resp_data;
      if_id_err_q   <= resp_err;
    end
  end

  assign pc_next_o = resp_pc_q;
  assign if_id_o = '{
          valid: if_id_valid_q,
          pc: if_id_pc_q,
          instr: if_id_instr_q,
          err: if_id_err_q
      };
endmodule
