module luna_regfile
  import luna_pkg::*;
#(
    parameter  int NUM_REGS   = 16,
    localparam int REG_ADDR_W = $clog2(NUM_REGS)
) (
    input  logic                  clk,
    input  logic                  rst_n,
    input  logic                  wr_en,
    input  logic [REG_ADDR_W-1:0] wr_addr,
    input  logic [      XLEN-1:0] wr_data,
    input  logic [REG_ADDR_W-1:0] rs1_addr,
    output logic [      XLEN-1:0] rs1_data,
    input  logic [REG_ADDR_W-1:0] rs2_addr,
    output logic [      XLEN-1:0] rs2_data
);
  logic [XLEN-1:0] regs[1:NUM_REGS-1];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int idx = 1; idx < NUM_REGS; idx++) begin
        regs[idx] <= '0;
      end
    end else if (wr_en && (wr_addr != '0)) begin
      regs[wr_addr] <= wr_data;
    end
  end

  assign rs1_data = (rs1_addr == '0) ? '0 : regs[rs1_addr];
  assign rs2_data = (rs2_addr == '0) ? '0 : regs[rs2_addr];
endmodule
