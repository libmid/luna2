module ahb_sram
  import luna_pkg::*;
  import bench_soc_pkg::*;
#(
    parameter int unsigned WORDS  = SRAM_WORDS,
    parameter int unsigned ADDR_W = $clog2(WORDS)
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    input  logic       [ADDR_W-1:0] i_haddr_i,
    input  ahb_trans_e              i_htrans_i,
    output logic       [  XLEN-1:0] i_hrdata_o,
    output logic                    i_hready_o,
    output logic                    i_hresp_o,
    input  logic                    d_hsel_i,
    input  logic       [ADDR_W+1:0] d_haddr_i,
    input  ahb_trans_e              d_htrans_i,
    input  ahb_size_e               d_hsize_i,
    input  logic                    d_hwrite_i,
    input  logic       [  XLEN-1:0] d_hwdata_i,
    input  logic                    d_hready_i,
    output logic       [  XLEN-1:0] d_hrdata_o,
    output logic                    d_hreadyout_o,
    output logic                    d_hresp_o
);

  logic      [  XLEN-1:0] mem       [0:WORDS-1];

  logic                   i_valid_q;
  logic      [ADDR_W-1:0] i_addr_q;

  logic                   d_valid_q;
  logic                   d_write_q;
  logic      [ADDR_W-1:0] d_addr_q;
  logic      [       1:0] d_off_q;
  ahb_size_e              d_size_q;

  logic      [       3:0] d_wstrb;

  always_comb begin
    case (d_size_q)
      HSIZE_BYTE: d_wstrb = 4'b0001 << d_off_q;
      HSIZE_HALF: d_wstrb = d_off_q[1] ? 4'b1100 : 4'b0011;
      default:    d_wstrb = 4'b1111;
    endcase
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      i_valid_q <= 1'b0;
      i_addr_q  <= '0;
      d_valid_q <= 1'b0;
      d_write_q <= 1'b0;
      d_addr_q  <= '0;
      d_off_q   <= 2'b00;
      d_size_q  <= HSIZE_WORD;
    end else begin
      i_valid_q <= (i_htrans_i == HTRANS_NONSEQ) || (i_htrans_i == HTRANS_SEQ);
      i_addr_q  <= i_haddr_i;

      if (d_hready_i) begin
        d_valid_q <= d_hsel_i && ((d_htrans_i == HTRANS_NONSEQ) || (d_htrans_i == HTRANS_SEQ));
        d_write_q <= d_hwrite_i;
        d_addr_q  <= d_haddr_i[ADDR_W+1:2];
        d_off_q   <= d_haddr_i[1:0];
        d_size_q  <= d_hsize_i;
      end
    end
  end

  always_ff @(posedge clk_i) begin
    if (d_valid_q && d_write_q) begin
      if (d_wstrb[0]) mem[d_addr_q][7:0] <= d_hwdata_i[7:0];
      if (d_wstrb[1]) mem[d_addr_q][15:8] <= d_hwdata_i[15:8];
      if (d_wstrb[2]) mem[d_addr_q][23:16] <= d_hwdata_i[23:16];
      if (d_wstrb[3]) mem[d_addr_q][31:24] <= d_hwdata_i[31:24];
    end
  end

  assign i_hrdata_o    = i_valid_q ? mem[i_addr_q] : '0;
  assign i_hready_o    = 1'b1;
  assign i_hresp_o     = 1'b0;

  assign d_hrdata_o    = (d_valid_q && !d_write_q) ? mem[d_addr_q] : '0;
  assign d_hreadyout_o = 1'b1;
  assign d_hresp_o     = 1'b0;

  initial begin
    string hex_file;
    if ($value$plusargs("hex=%s", hex_file)) begin
      $readmemh(hex_file, mem);
    end
  end
endmodule
