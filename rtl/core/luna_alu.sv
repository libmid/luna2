module luna_alu
  import luna_pkg::*;
(
    input  logic    [XLEN-1:0] a_i,
    input  logic    [XLEN-1:0] b_i,
    input  alu_op_e            op_i,
    output logic    [XLEN-1:0] out_o
);
  logic          sub;
  logic          sign_ext;
  logic [XLEN:0] a_ext;
  logic [XLEN:0] b_ext;
  logic [XLEN:0] b_xor;
  logic [XLEN:0] sum;
  logic [   4:0] sh;

  assign sub      = (op_i == ALU_SUB) || (op_i == ALU_SLT) || (op_i == ALU_SLTU);
  assign sign_ext = (op_i == ALU_SLT);
  assign a_ext    = {sign_ext && a_i[XLEN-1], a_i};
  assign b_ext    = {sign_ext && b_i[XLEN-1], b_i};
  assign b_xor    = sub ? ~b_ext : b_ext;
  assign sum      = a_ext + b_xor + {{XLEN{1'b0}}, sub};
  assign sh       = b_i[4:0];

  always_comb begin
    out_o = '0;
    unique case (op_i)
      ALU_ADD, ALU_SUB:  out_o = sum[XLEN-1:0];
      ALU_SLT, ALU_SLTU: out_o = {{(XLEN - 1) {1'b0}}, sum[XLEN]};
      ALU_SLL:           out_o = a_i << sh;
      ALU_SRL:           out_o = a_i >> sh;
      ALU_SRA:           out_o = $unsigned($signed(a_i) >>> sh);
      ALU_XOR:           out_o = a_i ^ b_i;
      ALU_OR:            out_o = a_i | b_i;
      ALU_AND:           out_o = a_i & b_i;
      default:           out_o = '0;
    endcase
  end
endmodule
