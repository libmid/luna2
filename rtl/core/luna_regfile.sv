module luna_regfile
  import luna_pkg::*;
#(
    parameter  int NUM_REGS   = 16,
    localparam int REG_ADDR_W = $clog2(NUM_REGS)
) (
    input  logic                  clk_i,
    input  logic                  wr_en_i,
    input  logic [REG_ADDR_W-1:0] wr_addr_i,
    input  logic [      XLEN-1:0] wr_data_i,
    input  logic [REG_ADDR_W-1:0] rs1_addr_i,
    output logic [      XLEN-1:0] rs1_data_o,
    input  logic [REG_ADDR_W-1:0] rs2_addr_i,
    output logic [      XLEN-1:0] rs2_data_o
);
  logic [XLEN-1:0] regs[1:NUM_REGS-1];

  always_ff @(posedge clk_i) begin
    // HACK: Not using a write port for each register makes yosys infer a 1W2R memory
    for (int idx = 1; idx < NUM_REGS; idx++) begin
      if (wr_en_i && (wr_addr_i == idx[REG_ADDR_W-1:0])) begin
        regs[idx] <= wr_data_i;
      end
    end
  end

  always_comb begin
    rs1_data_o = '0;
    rs2_data_o = '0;
    // HACK: See hack above ^ (this time its a yosys warning)
    for (int idx = 1; idx < NUM_REGS; idx++) begin
      if (rs1_addr_i == idx[REG_ADDR_W-1:0]) begin
        rs1_data_o |= regs[idx];
      end
      if (rs2_addr_i == idx[REG_ADDR_W-1:0]) begin
        rs2_data_o |= regs[idx];
      end
    end
  end
endmodule
