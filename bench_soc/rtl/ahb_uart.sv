module ahb_uart
  import luna_pkg::*;
  import bench_soc_pkg::*;
#(
    parameter int unsigned CLK_DIV = 16
) (
    input  logic                  clk_i,
    input  logic                  rst_ni,
    input  logic                  hsel_i,
    input  logic       [     7:0] haddr_i,
    input  ahb_trans_e            htrans_i,
    input  logic                  hwrite_i,
    input  logic       [     7:0] hwdata_i,
    input  logic                  hready_i,
    output logic       [XLEN-1:0] hrdata_o,
    output logic                  hreadyout_o,
    output logic                  hresp_o,
    output logic                  uart_tx_o
);
  localparam int unsigned DIV_W = $clog2(CLK_DIV);

  logic             valid_q;
  logic             write_q;
  logic [      7:0] addr_q;

  logic [      9:0] shift_q;
  logic [      3:0] bit_cnt_q;
  logic [DIV_W-1:0] div_cnt_q;
  logic             tx_busy;
  logic             tx_wr;

  assign tx_busy = (bit_cnt_q != 4'd0);
  assign tx_wr   = valid_q && write_q && (addr_q == UART_TX_OFFSET);

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      valid_q <= 1'b0;
      write_q <= 1'b0;
      addr_q  <= 8'h00;
    end else if (hready_i) begin
      valid_q <= hsel_i && ((htrans_i == HTRANS_NONSEQ) || (htrans_i == HTRANS_SEQ));
      write_q <= hwrite_i;
      addr_q  <= haddr_i;
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      shift_q   <= 10'h3FF;
      bit_cnt_q <= 4'd0;
      div_cnt_q <= '0;
    end else if (!tx_busy) begin
      if (tx_wr) begin
        shift_q   <= {1'b1, hwdata_i, 1'b0};
        bit_cnt_q <= 4'd10;
        div_cnt_q <= '0;
      end
    end else if (div_cnt_q == DIV_W'(CLK_DIV - 1)) begin
      div_cnt_q <= '0;
      shift_q   <= {1'b1, shift_q[9:1]};
      bit_cnt_q <= bit_cnt_q - 4'd1;
    end else begin
      div_cnt_q <= div_cnt_q + DIV_W'(1);
    end
  end

  assign hrdata_o = (valid_q && !write_q && (addr_q == UART_STATUS_OFFSET)) ? {31'b0, tx_busy} : '0;
  assign hreadyout_o = 1'b1;
  assign hresp_o = 1'b0;
  assign uart_tx_o = tx_busy ? shift_q[0] : 1'b1;
endmodule
