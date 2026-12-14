module luna_alu
  import luna_pkg::*;
(
    input  logic    [XLEN-1:0] a,
    input  logic    [XLEN-1:0] b,
    input  alu_op_e            op,
    output logic    [XLEN-1:0] out
);
  logic [4:0] sh;
  assign sh = b[4:0];

  always_comb begin
    out = '0;
    unique case (op)
      ALU_ADD:  out = a + b;
      ALU_SUB:  out = a - b;
      ALU_SLL:  out = a << sh;
      ALU_SLT:  out = {{(XLEN - 1) {1'b0}}, $signed(a) < $signed(b)};
      ALU_SLTU: out = {{(XLEN - 1) {1'b0}}, a < b};
      ALU_XOR:  out = a ^ b;
      ALU_SRL:  out = a >> sh;
      ALU_SRA:  out = $unsigned($signed(a) >>> sh);
      ALU_OR:   out = a | b;
      ALU_AND:  out = a & b;
      default:  out = '0;
    endcase
  end
endmodule
