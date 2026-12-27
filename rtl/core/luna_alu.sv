module luna_alu
  import luna_pkg::*;
(
    input  logic    [XLEN-1:0] a_i,
    input  logic    [XLEN-1:0] b_i,
    input  alu_op_e            op_i,
    output logic    [XLEN-1:0] out_o
);
  function automatic logic [XLEN-1:0] bit_reverse(input logic [XLEN-1:0] val);
    for (int i = 0; i < XLEN; i++) begin
      bit_reverse[i] = val[XLEN-1-i];
    end
  endfunction

  function automatic logic [XLEN-1:0] barrel_rshift(input logic [XLEN-1:0] val,
                                                    input logic [4:0] amt, input logic fill);
    logic [XLEN-1:0] s0, s1, s2, s3;
    s0            = amt[0] ? {fill, val[XLEN-1:1]} : val;
    s1            = amt[1] ? {{2{fill}}, s0[XLEN-1:2]} : s0;
    s2            = amt[2] ? {{4{fill}}, s1[XLEN-1:4]} : s1;
    s3            = amt[3] ? {{8{fill}}, s2[XLEN-1:8]} : s2;
    barrel_rshift = amt[4] ? {{16{fill}}, s3[XLEN-1:16]} : s3;
  endfunction

  logic            sub;
  logic            sign_ext;
  logic [  XLEN:0] a_ext;
  logic [  XLEN:0] b_ext;
  logic [  XLEN:0] b_xor;
  logic [  XLEN:0] sum;
  logic [     4:0] sh;
  logic            sh_left;
  logic            sh_fill;
  logic [XLEN-1:0] sh_in;
  logic [XLEN-1:0] sh_right;
  logic [XLEN-1:0] sh_out;

  assign sub      = (op_i == ALU_SUB) || (op_i == ALU_SLT) || (op_i == ALU_SLTU);
  assign sign_ext = (op_i == ALU_SLT);
  assign a_ext    = {sign_ext && a_i[XLEN-1], a_i};
  assign b_ext    = {sign_ext && b_i[XLEN-1], b_i};
  assign b_xor    = sub ? ~b_ext : b_ext;
  assign sum      = a_ext + b_xor + {{XLEN{1'b0}}, sub};

  assign sh       = b_i[4:0];
  assign sh_left  = (op_i == ALU_SLL);
  assign sh_fill  = (op_i == ALU_SRA) && a_i[XLEN-1];
  assign sh_in    = sh_left ? bit_reverse(a_i) : a_i;
  assign sh_right = barrel_rshift(sh_in, sh, sh_fill);
  assign sh_out   = sh_left ? bit_reverse(sh_right) : sh_right;

  always_comb begin
    out_o = '0;
    unique case (op_i)
      ALU_ADD, ALU_SUB:          out_o = sum[XLEN-1:0];
      ALU_SLT, ALU_SLTU:         out_o = {{(XLEN - 1) {1'b0}}, sum[XLEN]};
      ALU_SLL, ALU_SRL, ALU_SRA: out_o = sh_out;
      ALU_XOR:                   out_o = a_i ^ b_i;
      ALU_OR:                    out_o = a_i | b_i;
      ALU_AND:                   out_o = a_i & b_i;
      default:                   out_o = '0;
    endcase
  end
endmodule
