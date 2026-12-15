module luna_decoder
  import luna_pkg::*;
(
    input  logic       [XLEN-1:0] instr,
    output opcode_e               opcode,
    output logic       [     3:0] rd_addr,
    output logic       [     3:0] rs1_addr,
    output logic       [     3:0] rs2_addr,
    output logic       [     2:0] funct3,
    output logic       [     6:0] funct7,
    output imm_type_e             imm_type,
    output logic       [XLEN-1:0] imm,
    output alu_op_e               alu_op,
    output alu_src_a_e            alu_src_a,
    output alu_src_b_e            alu_src_b,
    output br_op_e                br_op,
    output logic                  is_branch,
    output logic                  is_jump,
    output logic                  is_jalr,
    output lsu_op_e               lsu_op,
    output logic                  mem_read,
    output logic                  mem_write,
    output wb_sel_e               wb_sel,
    output logic                  rf_wr_en,
    output logic                  illegal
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
    imm_type   = IMM_NONE;
    alu_op     = ALU_ADD;
    alu_src_a  = ALU_A_RS1;
    alu_src_b  = ALU_B_IMM;
    br_op      = BR_NONE;
    is_branch  = 1'b0;
    is_jump    = 1'b0;
    is_jalr    = 1'b0;
    lsu_op     = LSU_NONE;
    mem_read   = 1'b0;
    mem_write  = 1'b0;
    wb_sel     = WB_ALU;
    rf_wr_en   = 1'b0;

    case (opcode)
      OP_LUI: begin
        use_rd    = 1'b1;
        imm_type  = IMM_U;
        alu_src_a = ALU_A_ZERO;
        alu_src_b = ALU_B_IMM;
      end
      OP_AUIPC: begin
        use_rd    = 1'b1;
        imm_type  = IMM_U;
        alu_src_a = ALU_A_PC;
        alu_src_b = ALU_B_IMM;
      end
      OP_JAL: begin
        use_rd    = 1'b1;
        imm_type  = IMM_J;
        alu_src_a = ALU_A_PC;
        alu_src_b = ALU_B_IMM;
        is_jump   = 1'b1;
        wb_sel    = WB_PC4;
      end
      OP_JALR: begin
        use_rd     = 1'b1;
        use_rs1    = 1'b1;
        imm_type   = IMM_I;
        alu_src_a  = ALU_A_RS1;
        alu_src_b  = ALU_B_IMM;
        is_jump    = 1'b1;
        is_jalr    = 1'b1;
        wb_sel     = WB_PC4;
        op_illegal = (funct3 != 3'b000);
      end
      OP_LOAD: begin
        use_rd    = 1'b1;
        use_rs1   = 1'b1;
        imm_type  = IMM_I;
        alu_src_a = ALU_A_RS1;
        alu_src_b = ALU_B_IMM;
        mem_read  = 1'b1;
        wb_sel    = WB_LSU;
        case (funct3)
          3'b000:  lsu_op = LSU_BYTE;
          3'b001:  lsu_op = LSU_HALF;
          3'b010:  lsu_op = LSU_WORD;
          3'b100:  lsu_op = LSU_BYTEU;
          3'b101:  lsu_op = LSU_HALFU;
          default: op_illegal = 1'b1;
        endcase
      end
      OP_BRANCH: begin
        use_rs1   = 1'b1;
        use_rs2   = 1'b1;
        imm_type  = IMM_B;
        alu_src_a = ALU_A_PC;
        alu_src_b = ALU_B_IMM;
        is_branch = 1'b1;
        case (funct3)
          3'b000:  br_op = BR_EQ;
          3'b001:  br_op = BR_NE;
          3'b100:  br_op = BR_LT;
          3'b101:  br_op = BR_GE;
          3'b110:  br_op = BR_LTU;
          3'b111:  br_op = BR_GEU;
          default: op_illegal = 1'b1;
        endcase
      end
      OP_STORE: begin
        use_rs1   = 1'b1;
        use_rs2   = 1'b1;
        imm_type  = IMM_S;
        alu_src_a = ALU_A_RS1;
        alu_src_b = ALU_B_IMM;
        mem_write = 1'b1;
        case (funct3)
          3'b000:  lsu_op = LSU_BYTE;
          3'b001:  lsu_op = LSU_HALF;
          3'b010:  lsu_op = LSU_WORD;
          default: op_illegal = 1'b1;
        endcase
      end
      OP_IMM: begin
        use_rd    = 1'b1;
        use_rs1   = 1'b1;
        imm_type  = IMM_I;
        alu_src_a = ALU_A_RS1;
        alu_src_b = ALU_B_IMM;
        case (funct3)
          3'b000:  alu_op = ALU_ADD;
          3'b010:  alu_op = ALU_SLT;
          3'b011:  alu_op = ALU_SLTU;
          3'b100:  alu_op = ALU_XOR;
          3'b110:  alu_op = ALU_OR;
          3'b111:  alu_op = ALU_AND;
          3'b001: begin
            alu_op     = ALU_SLL;
            op_illegal = (funct7 != 7'b0000000);
          end
          3'b101: begin
            if (funct7 == 7'b0000000) begin
              alu_op = ALU_SRL;
            end else if (funct7 == 7'b0100000) begin
              alu_op = ALU_SRA;
            end else begin
              op_illegal = 1'b1;
            end
          end
          default: op_illegal = 1'b1;
        endcase
      end
      OP_REG: begin
        use_rd    = 1'b1;
        use_rs1   = 1'b1;
        use_rs2   = 1'b1;
        alu_src_a = ALU_A_RS1;
        alu_src_b = ALU_B_RS2;
        case (funct3)
          3'b000: begin
            if (funct7 == 7'b0000000) begin
              alu_op = ALU_ADD;
            end else if (funct7 == 7'b0100000) begin
              alu_op = ALU_SUB;
            end else begin
              op_illegal = 1'b1;
            end
          end
          3'b001: begin
            alu_op     = ALU_SLL;
            op_illegal = (funct7 != 7'b0000000);
          end
          3'b010: begin
            alu_op     = ALU_SLT;
            op_illegal = (funct7 != 7'b0000000);
          end
          3'b011: begin
            alu_op     = ALU_SLTU;
            op_illegal = (funct7 != 7'b0000000);
          end
          3'b100: begin
            alu_op     = ALU_XOR;
            op_illegal = (funct7 != 7'b0000000);
          end
          3'b101: begin
            if (funct7 == 7'b0000000) begin
              alu_op = ALU_SRL;
            end else if (funct7 == 7'b0100000) begin
              alu_op = ALU_SRA;
            end else begin
              op_illegal = 1'b1;
            end
          end
          3'b110: begin
            alu_op     = ALU_OR;
            op_illegal = (funct7 != 7'b0000000);
          end
          3'b111: begin
            alu_op     = ALU_AND;
            op_illegal = (funct7 != 7'b0000000);
          end
          default: op_illegal = 1'b1;
        endcase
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
    rf_wr_en    = use_rd && !illegal;
    if (illegal) begin
      mem_read  = 1'b0;
      mem_write = 1'b0;
    end

    case (imm_type)
      IMM_I:   imm = {{20{instr[31]}}, instr[31:20]};
      IMM_S:   imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};
      IMM_B:   imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
      IMM_U:   imm = {instr[31:12], 12'b0};
      IMM_J:   imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
      default: imm = '0;
    endcase
  end
endmodule
