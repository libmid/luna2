module luna_csr
  import luna_pkg::*;
#(
    parameter logic [XLEN-1:0] HART_ID = 32'h0000_0000
) (
    input  logic               clk_i,
    input  logic               rst_ni,
    input  csr_op_e            csr_op_i,
    input  logic    [    11:0] csr_addr_i,
    input  logic    [XLEN-1:0] csr_wdata_i,
    input  logic               csr_we_i,
    output logic    [XLEN-1:0] csr_rdata_o,
    output logic               csr_illegal_o
);
  logic            mie_q;
  logic            mpie_q;
  logic            msie_q;
  logic            mtie_q;
  logic            meie_q;
  logic [    29:0] mtvec_base_q;
  logic            mtvec_mode_q;
  logic [XLEN-1:0] mscratch_q;
  logic [    29:0] mepc_q;
  logic [XLEN-1:0] mcause_q;

  logic            addr_valid;
  logic            csr_ro;
  logic [XLEN-1:0] next_val;

  always_comb begin
    csr_rdata_o = '0;
    addr_valid  = 1'b1;
    csr_ro      = 1'b0;

    case (csr_addr_i)
      CSR_MSTATUS:  csr_rdata_o = {19'b0, PRIV_M, 3'b0, mpie_q, 3'b0, mie_q, 3'b0};
      CSR_MISA: begin
        csr_rdata_o = MISA_RV32E;
        csr_ro      = 1'b1;
      end
      CSR_MIE:      csr_rdata_o = {20'b0, meie_q, 3'b0, mtie_q, 3'b0, msie_q, 3'b0};
      CSR_MTVEC:    csr_rdata_o = {mtvec_base_q, 1'b0, mtvec_mode_q};
      CSR_MSCRATCH: csr_rdata_o = mscratch_q;
      CSR_MEPC:     csr_rdata_o = {mepc_q, 2'b00};
      CSR_MCAUSE:   csr_rdata_o = mcause_q;
      CSR_MIP: begin
        csr_rdata_o = 32'h0000_0000;
        csr_ro      = 1'b1;
      end
      CSR_MHARTID: begin
        csr_rdata_o = HART_ID;
        csr_ro      = 1'b1;
      end
      default:      addr_valid = 1'b0;
    endcase

    csr_illegal_o = (csr_op_i != CSR_NONE) && (!addr_valid || (csr_we_i && csr_ro));

    case (csr_op_i)
      CSR_RW:  next_val = csr_wdata_i;
      CSR_RS:  next_val = csr_rdata_o | csr_wdata_i;
      CSR_RC:  next_val = csr_rdata_o & ~csr_wdata_i;
      default: next_val = csr_rdata_o;
    endcase
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      mie_q        <= 1'b0;
      mpie_q       <= 1'b0;
      msie_q       <= 1'b0;
      mtie_q       <= 1'b0;
      meie_q       <= 1'b0;
      mtvec_base_q <= 30'd0;
      mtvec_mode_q <= 1'b0;
      mscratch_q   <= '0;
      mepc_q       <= 30'd0;
      mcause_q     <= '0;
    end else if ((csr_op_i != CSR_NONE) && csr_we_i && !csr_illegal_o) begin
      case (csr_addr_i)
        CSR_MSTATUS: begin
          mie_q  <= next_val[MSTATUS_MIE_BIT];
          mpie_q <= next_val[MSTATUS_MPIE_BIT];
        end
        CSR_MIE: begin
          msie_q <= next_val[MIE_MSIE_BIT];
          mtie_q <= next_val[MIE_MTIE_BIT];
          meie_q <= next_val[MIE_MEIE_BIT];
        end
        CSR_MTVEC: begin
          mtvec_base_q <= next_val[31:2];
          mtvec_mode_q <= next_val[0];
        end
        CSR_MSCRATCH: mscratch_q <= next_val;
        CSR_MEPC: mepc_q <= next_val[31:2];
        CSR_MCAUSE: mcause_q <= next_val;
        default: ;
      endcase
    end
  end
endmodule
