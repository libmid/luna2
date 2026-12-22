module luna_alu
  import luna_pkg::*;
(
    input  logic    [XLEN-1:0] a_i,
    input  logic    [XLEN-1:0] b_i,
    input  alu_op_e            op_i,
    output logic    [XLEN-1:0] out_o
);
  logic [4:0] sh;
  logic [XLEN-1:0] b_eff;
  logic [XLEN-1:0] sum;

  assign sh = b_i[4:0];
  assign b_eff = (op_i == ALU_SUB) ? ~b_i + 1'b1 : b_i;

  always_comb begin
    out_o = '0;
    sum   = a_i + b_eff;

    unique case (op_i)
      ALU_ADD, ALU_SUB: out_o = sum;
      ALU_SLL: out_o = a_i << sh;
      ALU_SLT: out_o = {{(XLEN - 1) {1'b0}}, $signed(a_i) < $signed(b_i)};
      ALU_SLTU: out_o = {{(XLEN - 1) {1'b0}}, a_i < b_i};
      ALU_XOR: out_o = a_i ^ b_i;
      ALU_SRL: out_o = a_i >> sh;
      ALU_SRA: out_o = $unsigned($signed(a_i) >>> sh);
      ALU_OR: out_o = a_i | b_i;
      ALU_AND: out_o = a_i & b_i;
      default: out_o = '0;
    endcase
  end
endmodule
