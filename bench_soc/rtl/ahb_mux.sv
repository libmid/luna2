module ahb_mux
  import luna_pkg::*;
  import bench_soc_pkg::*;
(
    input  logic                  clk_i,
    input  logic                  rst_ni,
    input  logic       [XLEN-1:0] haddr_i,
    input  ahb_trans_e            htrans_i,
    output logic       [XLEN-1:0] hrdata_o,
    output logic                  hready_o,
    output logic                  hresp_o,
    output logic                  hsel_sram_o,
    input  logic       [XLEN-1:0] sram_hrdata_i,
    input  logic                  sram_hreadyout_i,
    input  logic                  sram_hresp_i,
    output logic                  hsel_uart_o,
    input  logic       [XLEN-1:0] uart_hrdata_i,
    input  logic                  uart_hreadyout_i,
    input  logic                  uart_hresp_i
);
  logic sel_sram_q;
  logic sel_uart_q;
  logic sel_err_q;
  logic active_trans;

  assign active_trans = (htrans_i == HTRANS_NONSEQ) || (htrans_i == HTRANS_SEQ);
  assign hsel_sram_o  = active_trans && (haddr_i[XLEN-1:SRAM_ADDR_W+2] == '0);
  assign hsel_uart_o  = active_trans && ((haddr_i & UART_MASK) == UART_BASE);

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      sel_sram_q <= 1'b0;
      sel_uart_q <= 1'b0;
      sel_err_q  <= 1'b0;
    end else if (hready_o) begin
      sel_sram_q <= hsel_sram_o;
      sel_uart_q <= hsel_uart_o;
      sel_err_q  <= active_trans && !hsel_sram_o && !hsel_uart_o;
    end
  end

  always_comb begin
    if (sel_sram_q) begin
      hrdata_o = sram_hrdata_i;
      hready_o = sram_hreadyout_i;
      hresp_o  = sram_hresp_i;
    end else if (sel_uart_q) begin
      hrdata_o = uart_hrdata_i;
      hready_o = uart_hreadyout_i;
      hresp_o  = uart_hresp_i;
    end else if (sel_err_q) begin
      hrdata_o = '0;
      hready_o = 1'b1;
      hresp_o  = 1'b1;
    end else begin
      hrdata_o = '0;
      hready_o = 1'b1;
      hresp_o  = 1'b0;
    end
  end
endmodule
