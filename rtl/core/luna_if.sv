module luna_if
  import luna_pkg::*;
#(
    parameter logic [XLEN-1:0] RESET_PC = 32'h0000_0000
) (
    input  logic                  clk,
    input  logic                  rst_n,
    input  logic                  stall,
    input  logic                  redirect_valid,
    input  logic       [XLEN-1:0] redirect_pc,
    output logic                  id_valid,
    output logic       [XLEN-1:0] id_pc,
    output logic       [XLEN-1:0] id_instr,
    output logic                  id_err,
    output logic       [XLEN-1:0] i_haddr,
    output ahb_trans_e            i_htrans,
    output logic       [     2:0] i_hsize,
    output logic       [     2:0] i_hburst,
    output logic       [     3:0] i_hprot,
    output logic                  i_hwrite,
    input  logic       [XLEN-1:0] i_hrdata,
    input  logic                  i_hready,
    input  logic                  i_hresp
);
  logic [XLEN-1:0] fetch_pc_q;
  logic [XLEN-1:0] resp_pc_q;
  logic            id_valid_q;
  logic [XLEN-1:0] id_pc_q;
  logic [XLEN-1:0] id_instr_q;
  logic            id_err_q;

  logic            req_valid;
  logic            req_ready;
  logic            resp_valid;
  logic [XLEN-1:0] resp_data;
  logic            resp_err;
  logic            resp_ready;

  assign req_valid  = !redirect_valid;
  assign resp_ready = !stall && !redirect_valid;

  luna_ahb_if_master u_ahb_if (
      .clk       (clk),
      .rst_n     (rst_n),
      .req_valid (req_valid),
      .req_addr  (fetch_pc_q),
      .req_ready (req_ready),
      .flush     (redirect_valid),
      .resp_valid(resp_valid),
      .resp_data (resp_data),
      .resp_err  (resp_err),
      .resp_ready(resp_ready),
      .haddr     (i_haddr),
      .htrans    (i_htrans),
      .hsize     (i_hsize),
      .hburst    (i_hburst),
      .hprot     (i_hprot),
      .hwrite    (i_hwrite),
      .hrdata    (i_hrdata),
      .hready    (i_hready),
      .hresp     (i_hresp)
  );

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      fetch_pc_q <= RESET_PC;
      resp_pc_q  <= RESET_PC;
      id_valid_q <= 1'b0;
      id_pc_q    <= '0;
      id_instr_q <= '0;
      id_err_q   <= 1'b0;
    end else begin
      if (redirect_valid) begin
        fetch_pc_q <= redirect_pc;
        resp_pc_q  <= redirect_pc;
        id_valid_q <= 1'b0;
      end else begin
        if (req_valid && req_ready) begin
          fetch_pc_q <= fetch_pc_q + 32'd4;
        end
        if (resp_valid && resp_ready) begin
          resp_pc_q <= resp_pc_q + 32'd4;
        end
        if (!stall) begin
          id_valid_q <= resp_valid;
          if (resp_valid) begin
            id_pc_q    <= resp_pc_q;
            id_instr_q <= resp_data;
            id_err_q   <= resp_err;
          end
        end
      end
    end
  end

  assign id_valid = id_valid_q;
  assign id_pc    = id_pc_q;
  assign id_instr = id_instr_q;
  assign id_err   = id_err_q;
endmodule
