package bench_soc_pkg;
  localparam logic [31:0] SRAM_BASE = 32'h0000_0000;
  localparam int unsigned SRAM_BYTES = 64 * 1024;
  localparam int unsigned SRAM_WORDS = SRAM_BYTES / 4;
  localparam int unsigned SRAM_ADDR_W = $clog2(SRAM_WORDS);

  localparam logic [31:0] UART_BASE = 32'h1000_0000;
  localparam logic [31:0] UART_MASK = 32'hFFFF_FF00;
  localparam logic [7:0] UART_TX_OFFSET = 8'h00;
  localparam logic [7:0] UART_STATUS_OFFSET = 8'h04;
endpackage
