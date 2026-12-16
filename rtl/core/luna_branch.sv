module luna_branch
  import luna_pkg::*;
(
    input  logic   [XLEN-1:0] rs1_data_i,
    input  logic   [XLEN-1:0] rs2_data_i,
    input  br_op_e            br_op_i,
    output logic              taken_o
);
  logic            en;
  logic [XLEN-1:0] op_a;
  logic [XLEN-1:0] op_b;
  logic            eq;
  logic            lt;
  logic            ltu;

  assign en   = (br_op_i != BR_NONE);
  assign op_a = en ? rs1_data_i : '0;
  assign op_b = en ? rs2_data_i : '0;

  assign eq   = (op_a == op_b);
  assign lt   = ($signed(op_a) < $signed(op_b));
  assign ltu  = (op_a < op_b);

  always_comb begin
    taken_o = 1'b0;
    case (br_op_i)
      BR_EQ:   taken_o = eq;
      BR_NE:   taken_o = !eq;
      BR_LT:   taken_o = lt;
      BR_GE:   taken_o = !lt;
      BR_LTU:  taken_o = ltu;
      BR_GEU:  taken_o = !ltu;
      default: taken_o = 1'b0;
    endcase
  end
endmodule
