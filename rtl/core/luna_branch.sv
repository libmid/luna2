module luna_branch
  import luna_pkg::*;
(
    input  logic   [XLEN-1:0] rs1_data,
    input  logic   [XLEN-1:0] rs2_data,
    input  br_op_e            br_op,
    output logic              taken
);
  logic            en;
  logic [XLEN-1:0] op_a;
  logic [XLEN-1:0] op_b;
  logic            eq;
  logic            lt;
  logic            ltu;

  assign en   = (br_op != BR_NONE);
  assign op_a = en ? rs1_data : '0;
  assign op_b = en ? rs2_data : '0;

  assign eq   = (op_a == op_b);
  assign lt   = ($signed(op_a) < $signed(op_b));
  assign ltu  = (op_a < op_b);

  always_comb begin
    taken = 1'b0;
    case (br_op)
      BR_EQ:   taken = eq;
      BR_NE:   taken = !eq;
      BR_LT:   taken = lt;
      BR_GE:   taken = !lt;
      BR_LTU:  taken = ltu;
      BR_GEU:  taken = !ltu;
      default: taken = 1'b0;
    endcase
  end
endmodule
