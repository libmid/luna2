module luna_regfile
  import luna_pkg::*;
#(
    parameter  int NUM_REGS   = 16,
    localparam int REG_ADDR_W = $clog2(NUM_REGS)
) (
    input  logic                  clk_i,
    input  logic                  rst_ni,
    input  logic                  wr_en_i,
    input  logic [REG_ADDR_W-1:0] wr_addr_i,
    input  logic [      XLEN-1:0] wr_data_i,
    input  logic [REG_ADDR_W-1:0] rs1_addr_i,
    output logic [      XLEN-1:0] rs1_data_o,
    input  logic [REG_ADDR_W-1:0] rs2_addr_i,
    output logic [      XLEN-1:0] rs2_data_o
);
  logic [XLEN-1:0] regs[1:NUM_REGS-1];

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      for (int idx = 1; idx < NUM_REGS; idx++) begin
        regs[idx] <= '0;
      end
    end else if (wr_en_i && (wr_addr_i != '0)) begin
      regs[wr_addr_i] <= wr_data_i;
    end
  end

  assign rs1_data_o = (rs1_addr_i == '0) ? '0 : regs[rs1_addr_i];
  assign rs2_data_o = (rs2_addr_i == '0) ? '0 : regs[rs2_addr_i];
endmodule
