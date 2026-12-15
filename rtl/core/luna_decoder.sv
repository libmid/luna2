module luna_decoder
  import luna_pkg::*;
(
    input  logic    [XLEN-1:0] instr,
    output opcode_e            opcode,
    output logic    [     3:0] rd_addr,
    output logic    [     3:0] rs1_addr,
    output logic    [     3:0] rs2_addr,
    output logic    [     2:0] funct3,
    output logic    [     6:0] funct7,
    output logic               illegal
);
  logic use_rd;
  logic use_rs1;
  logic use_rs2;
  logic op_illegal;
  logic reg_illegal;

  assign opcode   = opcode_e'(instr[6:0]);
  assign rd_addr  = instr[10:7];
  assign funct3   = instr[14:12];
  assign rs1_addr = instr[18:15];
  assign rs2_addr = instr[23:20];
  assign funct7   = instr[31:25];

  always_comb begin
    use_rd     = 1'b0;
    use_rs1    = 1'b0;
    use_rs2    = 1'b0;
    op_illegal = 1'b0;

    case (opcode)
      OP_LUI, OP_AUIPC, OP_JAL: begin
        use_rd = 1'b1;
      end
      OP_JALR, OP_LOAD, OP_IMM: begin
        use_rd  = 1'b1;
        use_rs1 = 1'b1;
      end
      OP_BRANCH, OP_STORE: begin
        use_rs1 = 1'b1;
        use_rs2 = 1'b1;
      end
      OP_REG: begin
        use_rd  = 1'b1;
        use_rs1 = 1'b1;
        use_rs2 = 1'b1;
      end
      OP_FENCE: begin
        op_illegal = (funct3 != 3'b000);
      end
      OP_SYSTEM: begin
        op_illegal = (instr != 32'h0000_0073) && (instr != 32'h0010_0073);
      end
      default: begin
        op_illegal = 1'b1;
      end
    endcase

    reg_illegal = (use_rd && instr[11]) || (use_rs1 && instr[19]) || (use_rs2 && instr[24]);
    illegal     = op_illegal || reg_illegal;
  end
endmodule
