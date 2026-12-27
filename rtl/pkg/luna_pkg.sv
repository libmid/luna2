package luna_pkg;
  localparam int XLEN = 32;

  typedef enum logic [3:0] {
    ALU_ADD,
    ALU_SUB,
    ALU_SLL,
    ALU_SLT,
    ALU_SLTU,
    ALU_XOR,
    ALU_SRL,
    ALU_SRA,
    ALU_OR,
    ALU_AND
  } alu_op_e;

  typedef enum logic [6:0] {
    OP_LUI    = 7'b0110111,
    OP_AUIPC  = 7'b0010111,
    OP_JAL    = 7'b1101111,
    OP_JALR   = 7'b1100111,
    OP_BRANCH = 7'b1100011,
    OP_LOAD   = 7'b0000011,
    OP_STORE  = 7'b0100011,
    OP_IMM    = 7'b0010011,
    OP_REG    = 7'b0110011,
    OP_FENCE  = 7'b0001111,
    OP_SYSTEM = 7'b1110011
  } opcode_e;

  typedef enum logic [2:0] {
    IMM_NONE,
    IMM_I,
    IMM_S,
    IMM_B,
    IMM_U,
    IMM_J
  } imm_type_e;

  typedef enum logic [1:0] {
    ALU_A_RS1,
    ALU_A_PC,
    ALU_A_ZERO
  } alu_src_a_e;

  typedef enum logic {
    ALU_B_RS2,
    ALU_B_IMM
  } alu_src_b_e;

  typedef enum logic [2:0] {
    BR_NONE,
    BR_EQ,
    BR_NE,
    BR_LT,
    BR_GE,
    BR_LTU,
    BR_GEU
  } br_op_e;

  typedef enum logic [2:0] {
    LSU_NONE,
    LSU_BYTE,
    LSU_HALF,
    LSU_WORD,
    LSU_BYTEU,
    LSU_HALFU
  } lsu_op_e;

  typedef enum logic [1:0] {
    WB_ALU,
    WB_LSU,
    WB_PC4,
    WB_CSR
  } wb_sel_e;

  typedef enum logic [1:0] {
    CSR_NONE,
    CSR_RW,
    CSR_RS,
    CSR_RC
  } csr_op_e;

  typedef enum logic [1:0] {
    HTRANS_IDLE   = 2'b00,
    HTRANS_BUSY   = 2'b01,
    HTRANS_NONSEQ = 2'b10,
    HTRANS_SEQ    = 2'b11
  } ahb_trans_e;

  typedef enum logic [2:0] {
    HSIZE_BYTE = 3'b000,
    HSIZE_HALF = 3'b001,
    HSIZE_WORD = 3'b010
  } ahb_size_e;

  typedef struct packed {
    logic            valid;
    logic [XLEN-1:0] pc;
    logic [XLEN-1:0] instr;
    logic            err;
  } if_id_t;

  localparam logic [11:0] CSR_MSTATUS = 12'h300;
  localparam logic [11:0] CSR_MISA = 12'h301;
  localparam logic [11:0] CSR_MIE = 12'h304;
  localparam logic [11:0] CSR_MTVEC = 12'h305;
  localparam logic [11:0] CSR_MSCRATCH = 12'h340;
  localparam logic [11:0] CSR_MEPC = 12'h341;
  localparam logic [11:0] CSR_MCAUSE = 12'h342;
  localparam logic [11:0] CSR_MTVAL = 12'h343;
  localparam logic [11:0] CSR_MIP = 12'h344;
  localparam logic [11:0] CSR_MHARTID = 12'hF14;
  localparam logic [11:0] CSR_MCOUNTINHIBIT = 12'h320;
  localparam logic [11:0] CSR_MCYCLE = 12'hB00;
  localparam logic [11:0] CSR_MINSTRET = 12'hB02;
  localparam logic [11:0] CSR_MCYCLEH = 12'hB80;
  localparam logic [11:0] CSR_MINSTRETH = 12'hB82;

  localparam logic [XLEN-1:0] MISA_RV32E = 32'h4000_0010;
  localparam logic [1:0] PRIV_M = 2'b11;

  localparam int MSTATUS_MIE_BIT = 3;
  localparam int MSTATUS_MPIE_BIT = 7;
  localparam int MIE_MSIE_BIT = 3;
  localparam int MIE_MTIE_BIT = 7;
  localparam int MIE_MEIE_BIT = 11;
  localparam int MCOUNTINHIBIT_CY_BIT = 0;
  localparam int MCOUNTINHIBIT_IR_BIT = 2;

  localparam logic [XLEN-1:0] INSTR_ECALL = 32'h0000_0073;
  localparam logic [XLEN-1:0] INSTR_EBREAK = 32'h0010_0073;
  localparam logic [XLEN-1:0] INSTR_MRET = 32'h3020_0073;
  localparam logic [XLEN-1:0] INSTR_WFI = 32'h1050_0073;

  localparam int CAUSE_W = 5;

  localparam logic [CAUSE_W-1:0] CAUSE_INSTR_MISALIGNED = 5'd0;
  localparam logic [CAUSE_W-1:0] CAUSE_INSTR_ACCESS_FAULT = 5'd1;
  localparam logic [CAUSE_W-1:0] CAUSE_ILLEGAL_INSTR = 5'd2;
  localparam logic [CAUSE_W-1:0] CAUSE_BREAKPOINT = 5'd3;
  localparam logic [CAUSE_W-1:0] CAUSE_LOAD_MISALIGNED = 5'd4;
  localparam logic [CAUSE_W-1:0] CAUSE_LOAD_ACCESS_FAULT = 5'd5;
  localparam logic [CAUSE_W-1:0] CAUSE_STORE_MISALIGNED = 5'd6;
  localparam logic [CAUSE_W-1:0] CAUSE_STORE_ACCESS_FAULT = 5'd7;
  localparam logic [CAUSE_W-1:0] CAUSE_ECALL_M = 5'd11;
  localparam logic [CAUSE_W-1:0] CAUSE_SOFT_IRQ = {1'b1, 4'd3};
  localparam logic [CAUSE_W-1:0] CAUSE_TIMER_IRQ = {1'b1, 4'd7};
  localparam logic [CAUSE_W-1:0] CAUSE_EXT_IRQ = {1'b1, 4'd11};

  localparam logic [2:0] HBURST_SINGLE = 3'b000;
  localparam logic [3:0] HPROT_INSTR = 4'b0010;
  localparam logic [3:0] HPROT_DATA = 4'b0011;
endpackage
