module bench_soc_top
  import luna_pkg::*;
  import bench_soc_pkg::*;
#(
    parameter int unsigned UART_CLK_DIV = 16
) (
    input  logic clk_i,
    input  logic rst_ni,
    output logic uart_tx_o,
    output logic wfi_o,
    output logic illegal_o
);
  logic       [XLEN-1:0] i_haddr;
  ahb_trans_e            i_htrans;
  logic       [XLEN-1:0] i_hrdata;
  logic                  i_hready;
  logic                  i_hresp;

  logic       [XLEN-1:0] d_haddr;
  ahb_trans_e            d_htrans;
  ahb_size_e             d_hsize;
  logic                  d_hwrite;
  logic       [XLEN-1:0] d_hwdata;
  logic       [XLEN-1:0] d_hrdata;
  logic                  d_hready;
  logic                  d_hresp;

  logic                  hsel_sram;
  logic       [XLEN-1:0] sram_hrdata;
  logic                  sram_hreadyout;
  logic                  sram_hresp;

  logic                  hsel_uart;
  logic       [XLEN-1:0] uart_hrdata;
  logic                  uart_hreadyout;
  logic                  uart_hresp;

  luna_core_top #(
      .RESET_PC       (SRAM_BASE),
      .HART_ID        (32'd0),
      .ENABLE_PERF_CSR(1'b1)
  ) u_core (
      .clk_i      (clk_i),
      .rst_ni     (rst_ni),
      .i_haddr_o  (i_haddr),
      .i_htrans_o (i_htrans),
      .i_hsize_o  (),
      .i_hburst_o (),
      .i_hprot_o  (),
      .i_hwrite_o (),
      .i_hrdata_i (i_hrdata),
      .i_hready_i (i_hready),
      .i_hresp_i  (i_hresp),
      .d_haddr_o  (d_haddr),
      .d_htrans_o (d_htrans),
      .d_hsize_o  (d_hsize),
      .d_hburst_o (),
      .d_hprot_o  (),
      .d_hwrite_o (d_hwrite),
      .d_hwdata_o (d_hwdata),
      .d_hrdata_i (d_hrdata),
      .d_hready_i (d_hready),
      .d_hresp_i  (d_hresp),
      .irq_soft_i (1'b0),
      .irq_timer_i(1'b0),
      .irq_ext_i  (1'b0),
      .wfi_o      (wfi_o),
      .illegal_o  (illegal_o)
  );

  ahb_mux u_ahb_mux (
      .clk_i           (clk_i),
      .rst_ni          (rst_ni),
      .haddr_i         (d_haddr),
      .htrans_i        (d_htrans),
      .hrdata_o        (d_hrdata),
      .hready_o        (d_hready),
      .hresp_o         (d_hresp),
      .hsel_sram_o     (hsel_sram),
      .sram_hrdata_i   (sram_hrdata),
      .sram_hreadyout_i(sram_hreadyout),
      .sram_hresp_i    (sram_hresp),
      .hsel_uart_o     (hsel_uart),
      .uart_hrdata_i   (uart_hrdata),
      .uart_hreadyout_i(uart_hreadyout),
      .uart_hresp_i    (uart_hresp)
  );

  ahb_sram #(
      .WORDS(SRAM_WORDS)
  ) u_sram (
      .clk_i        (clk_i),
      .rst_ni       (rst_ni),
      .i_haddr_i    (i_haddr[SRAM_ADDR_W+1:2]),
      .i_htrans_i   (i_htrans),
      .i_hrdata_o   (i_hrdata),
      .i_hready_o   (i_hready),
      .i_hresp_o    (i_hresp),
      .d_hsel_i     (hsel_sram),
      .d_haddr_i    (d_haddr[SRAM_ADDR_W+1:0]),
      .d_htrans_i   (d_htrans),
      .d_hsize_i    (d_hsize),
      .d_hwrite_i   (d_hwrite),
      .d_hwdata_i   (d_hwdata),
      .d_hready_i   (d_hready),
      .d_hrdata_o   (sram_hrdata),
      .d_hreadyout_o(sram_hreadyout),
      .d_hresp_o    (sram_hresp)
  );

  ahb_uart #(
      .CLK_DIV(UART_CLK_DIV)
  ) u_uart (
      .clk_i      (clk_i),
      .rst_ni     (rst_ni),
      .hsel_i     (hsel_uart),
      .haddr_i    (d_haddr[7:0]),
      .htrans_i   (d_htrans),
      .hwrite_i   (d_hwrite),
      .hwdata_i   (d_hwdata[7:0]),
      .hready_i   (d_hready),
      .hrdata_o   (uart_hrdata),
      .hreadyout_o(uart_hreadyout),
      .hresp_o    (uart_hresp),
      .uart_tx_o  (uart_tx_o)
  );
endmodule
