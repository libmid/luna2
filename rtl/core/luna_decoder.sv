module luna_decoder
  import luna_pkg::*;
(
    input  logic       [XLEN-1:0] instr_i,
    output opcode_e               opcode_o,
    output logic       [     3:0] rd_addr_o,
    output logic       [     3:0] rs1_addr_o,
    output logic       [     3:0] rs2_addr_o,
    output logic       [     2:0] funct3_o,
    output logic       [     6:0] funct7_o,
    output imm_type_e             imm_type_o,
    output logic       [XLEN-1:0] imm_o,
    output alu_op_e               alu_op_o,
    output alu_src_a_e            alu_src_a_o,
    output alu_src_b_e            alu_src_b_o,
    output br_op_e                br_op_o,
    output logic                  is_branch_o,
    output logic                  is_jump_o,
    output logic                  is_jalr_o,
    output lsu_op_e               lsu_op_o,
    output logic                  mem_read_o,
    output logic                  mem_write_o,
    output wb_sel_e               wb_sel_o,
    output logic                  rf_wr_en_o,
    output csr_op_e               csr_op_o,
    output logic                  csr_use_imm_o,
    output logic       [    11:0] csr_addr_o,
    output logic       [     4:0] csr_zimm_o,
    output logic                  is_ecall_o,
    output logic                  is_ebreak_o,
    output logic                  is_mret_o,
    output logic                  is_wfi_o,
    output logic                  illegal_o
);
  logic use_rd;
  logic use_rs1;
  logic use_rs2;
  logic op_illegal;
  logic reg_illegal;

  assign opcode_o   = opcode_e'(instr_i[6:0]);
  assign rd_addr_o  = instr_i[10:7];
  assign funct3_o   = instr_i[14:12];
  assign rs1_addr_o = instr_i[18:15];
  assign rs2_addr_o = instr_i[23:20];
  assign funct7_o   = instr_i[31:25];
  assign csr_addr_o = instr_i[31:20];
  assign csr_zimm_o = instr_i[19:15];

  always_comb begin
    use_rd        = 1'b0;
    use_rs1       = 1'b0;
    use_rs2       = 1'b0;
    op_illegal    = 1'b0;
    imm_type_o    = IMM_NONE;
    alu_op_o      = ALU_ADD;
    alu_src_a_o   = ALU_A_RS1;
    alu_src_b_o   = ALU_B_IMM;
    br_op_o       = BR_NONE;
    is_branch_o   = 1'b0;
    is_jump_o     = 1'b0;
    is_jalr_o     = 1'b0;
    lsu_op_o      = LSU_NONE;
    mem_read_o    = 1'b0;
    mem_write_o   = 1'b0;
    wb_sel_o      = WB_ALU;
    rf_wr_en_o    = 1'b0;
    csr_op_o      = CSR_NONE;
    csr_use_imm_o = 1'b0;
    is_ecall_o    = 1'b0;
    is_ebreak_o   = 1'b0;
    is_mret_o     = 1'b0;
    is_wfi_o      = 1'b0;

    case (opcode_o)
      OP_LUI: begin
        use_rd      = 1'b1;
        imm_type_o  = IMM_U;
        alu_src_a_o = ALU_A_ZERO;
        alu_src_b_o = ALU_B_IMM;
      end
      OP_AUIPC: begin
        use_rd      = 1'b1;
        imm_type_o  = IMM_U;
        alu_src_a_o = ALU_A_PC;
        alu_src_b_o = ALU_B_IMM;
      end
      OP_JAL: begin
        use_rd      = 1'b1;
        imm_type_o  = IMM_J;
        alu_src_a_o = ALU_A_PC;
        alu_src_b_o = ALU_B_IMM;
        is_jump_o   = 1'b1;
        wb_sel_o    = WB_PC4;
      end
      OP_JALR: begin
        use_rd      = 1'b1;
        use_rs1     = 1'b1;
        imm_type_o  = IMM_I;
        alu_src_a_o = ALU_A_RS1;
        alu_src_b_o = ALU_B_IMM;
        is_jump_o   = 1'b1;
        is_jalr_o   = 1'b1;
        wb_sel_o    = WB_PC4;
        op_illegal  = (funct3_o != 3'b000);
      end
      OP_LOAD: begin
        use_rd      = 1'b1;
        use_rs1     = 1'b1;
        imm_type_o  = IMM_I;
        alu_src_a_o = ALU_A_RS1;
        alu_src_b_o = ALU_B_IMM;
        mem_read_o  = 1'b1;
        wb_sel_o    = WB_LSU;
        case (funct3_o)
          3'b000:  lsu_op_o = LSU_BYTE;
          3'b001:  lsu_op_o = LSU_HALF;
          3'b010:  lsu_op_o = LSU_WORD;
          3'b100:  lsu_op_o = LSU_BYTEU;
          3'b101:  lsu_op_o = LSU_HALFU;
          default: op_illegal = 1'b1;
        endcase
      end
      OP_BRANCH: begin
        use_rs1     = 1'b1;
        use_rs2     = 1'b1;
        imm_type_o  = IMM_B;
        alu_src_a_o = ALU_A_PC;
        alu_src_b_o = ALU_B_IMM;
        is_branch_o = 1'b1;
        case (funct3_o)
          3'b000:  br_op_o = BR_EQ;
          3'b001:  br_op_o = BR_NE;
          3'b100:  br_op_o = BR_LT;
          3'b101:  br_op_o = BR_GE;
          3'b110:  br_op_o = BR_LTU;
          3'b111:  br_op_o = BR_GEU;
          default: op_illegal = 1'b1;
        endcase
      end
      OP_STORE: begin
        use_rs1     = 1'b1;
        use_rs2     = 1'b1;
        imm_type_o  = IMM_S;
        alu_src_a_o = ALU_A_RS1;
        alu_src_b_o = ALU_B_IMM;
        mem_write_o = 1'b1;
        case (funct3_o)
          3'b000:  lsu_op_o = LSU_BYTE;
          3'b001:  lsu_op_o = LSU_HALF;
          3'b010:  lsu_op_o = LSU_WORD;
          default: op_illegal = 1'b1;
        endcase
      end
      OP_IMM: begin
        use_rd      = 1'b1;
        use_rs1     = 1'b1;
        imm_type_o  = IMM_I;
        alu_src_a_o = ALU_A_RS1;
        alu_src_b_o = ALU_B_IMM;
        case (funct3_o)
          3'b000:  alu_op_o = ALU_ADD;
          3'b010:  alu_op_o = ALU_SLT;
          3'b011:  alu_op_o = ALU_SLTU;
          3'b100:  alu_op_o = ALU_XOR;
          3'b110:  alu_op_o = ALU_OR;
          3'b111:  alu_op_o = ALU_AND;
          3'b001: begin
            alu_op_o   = ALU_SLL;
            op_illegal = (funct7_o != 7'b0000000);
          end
          3'b101: begin
            if (funct7_o == 7'b0000000) begin
              alu_op_o = ALU_SRL;
            end else if (funct7_o == 7'b0100000) begin
              alu_op_o = ALU_SRA;
            end else begin
              op_illegal = 1'b1;
            end
          end
          default: op_illegal = 1'b1;
        endcase
      end
      OP_REG: begin
        use_rd      = 1'b1;
        use_rs1     = 1'b1;
        use_rs2     = 1'b1;
        alu_src_a_o = ALU_A_RS1;
        alu_src_b_o = ALU_B_RS2;
        case (funct3_o)
          3'b000: begin
            if (funct7_o == 7'b0000000) begin
              alu_op_o = ALU_ADD;
            end else if (funct7_o == 7'b0100000) begin
              alu_op_o = ALU_SUB;
            end else begin
              op_illegal = 1'b1;
            end
          end
          3'b001: begin
            alu_op_o   = ALU_SLL;
            op_illegal = (funct7_o != 7'b0000000);
          end
          3'b010: begin
            alu_op_o   = ALU_SLT;
            op_illegal = (funct7_o != 7'b0000000);
          end
          3'b011: begin
            alu_op_o   = ALU_SLTU;
            op_illegal = (funct7_o != 7'b0000000);
          end
          3'b100: begin
            alu_op_o   = ALU_XOR;
            op_illegal = (funct7_o != 7'b0000000);
          end
          3'b101: begin
            if (funct7_o == 7'b0000000) begin
              alu_op_o = ALU_SRL;
            end else if (funct7_o == 7'b0100000) begin
              alu_op_o = ALU_SRA;
            end else begin
              op_illegal = 1'b1;
            end
          end
          3'b110: begin
            alu_op_o   = ALU_OR;
            op_illegal = (funct7_o != 7'b0000000);
          end
          3'b111: begin
            alu_op_o   = ALU_AND;
            op_illegal = (funct7_o != 7'b0000000);
          end
          default: op_illegal = 1'b1;
        endcase
      end
      OP_FENCE: begin
        op_illegal = (funct3_o != 3'b000);
      end
      OP_SYSTEM: begin
        case (funct3_o)
          3'b000: begin
            if (instr_i == INSTR_ECALL) begin
              is_ecall_o = 1'b1;
            end else if (instr_i == INSTR_EBREAK) begin
              is_ebreak_o = 1'b1;
            end else if (instr_i == INSTR_MRET) begin
              is_mret_o = 1'b1;
            end else if (instr_i == INSTR_WFI) begin
              is_wfi_o = 1'b1;
            end else begin
              op_illegal = 1'b1;
            end
          end
          3'b001: begin
            use_rd   = 1'b1;
            use_rs1  = 1'b1;
            csr_op_o = CSR_RW;
            wb_sel_o = WB_CSR;
          end
          3'b010: begin
            use_rd   = 1'b1;
            use_rs1  = 1'b1;
            csr_op_o = CSR_RS;
            wb_sel_o = WB_CSR;
          end
          3'b011: begin
            use_rd   = 1'b1;
            use_rs1  = 1'b1;
            csr_op_o = CSR_RC;
            wb_sel_o = WB_CSR;
          end
          3'b101: begin
            use_rd        = 1'b1;
            csr_op_o      = CSR_RW;
            csr_use_imm_o = 1'b1;
            wb_sel_o      = WB_CSR;
          end
          3'b110: begin
            use_rd        = 1'b1;
            csr_op_o      = CSR_RS;
            csr_use_imm_o = 1'b1;
            wb_sel_o      = WB_CSR;
          end
          3'b111: begin
            use_rd        = 1'b1;
            csr_op_o      = CSR_RC;
            csr_use_imm_o = 1'b1;
            wb_sel_o      = WB_CSR;
          end
          default: op_illegal = 1'b1;
        endcase
      end
      default: begin
        op_illegal = 1'b1;
      end
    endcase

    reg_illegal = (use_rd && instr_i[11]) || (use_rs1 && instr_i[19]) || (use_rs2 && instr_i[24]);
    illegal_o   = op_illegal || reg_illegal;
    rf_wr_en_o  = use_rd && !illegal_o;
    if (illegal_o) begin
      mem_read_o  = 1'b0;
      mem_write_o = 1'b0;
      csr_op_o    = CSR_NONE;
    end

    case (imm_type_o)
      IMM_I: imm_o = {{20{instr_i[31]}}, instr_i[31:20]};
      IMM_S: imm_o = {{20{instr_i[31]}}, instr_i[31:25], instr_i[11:7]};
      IMM_B:
      imm_o = {{19{instr_i[31]}}, instr_i[31], instr_i[7], instr_i[30:25], instr_i[11:8], 1'b0};
      IMM_U: imm_o = {instr_i[31:12], 12'b0};
      IMM_J:
      imm_o = {{11{instr_i[31]}}, instr_i[31], instr_i[19:12], instr_i[20], instr_i[30:21], 1'b0};
      default: imm_o = '0;
    endcase
  end
endmodule
