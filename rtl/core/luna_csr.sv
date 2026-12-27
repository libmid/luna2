module luna_csr
  import luna_pkg::*;
#(
    parameter logic [XLEN-1:0] HART_ID         = 32'h0000_0000,
    parameter bit              ENABLE_PERF_CSR = 1'b1
) (
    input  logic                  clk_i,
    input  logic                  rst_ni,
    input  csr_op_e               csr_op_i,
    input  logic    [       11:0] csr_addr_i,
    input  logic    [   XLEN-1:0] csr_wdata_i,
    input  logic                  csr_we_i,
    input  logic                  instr_retire_i,
    input  logic                  trap_valid_i,
    input  logic    [   XLEN-1:2] trap_pc_i,
    input  logic    [CAUSE_W-1:0] trap_cause_i,
    input  logic    [   XLEN-1:0] trap_val_i,
    input  logic                  mret_valid_i,
    input  logic                  irq_soft_i,
    input  logic                  irq_timer_i,
    input  logic                  irq_ext_i,
    output logic    [   XLEN-1:0] csr_rdata_o,
    output logic                  csr_illegal_o,
    output logic                  irq_pending_o,
    output logic                  irq_valid_o,
    output logic    [CAUSE_W-1:0] irq_cause_o,
    output logic    [   XLEN-1:0] trap_target_o,
    output logic    [   XLEN-1:0] mepc_o
);
  logic               mie_q;
  logic               mpie_q;
  logic               msie_q;
  logic               mtie_q;
  logic               meie_q;
  logic [       29:0] mtvec_base_q;
  logic               mtvec_mode_q;
  logic [   XLEN-1:0] mscratch_q;
  logic [       29:0] mepc_q;
  logic [CAUSE_W-1:0] mcause_q;
  logic [   XLEN-1:0] mtval_q;
  logic               mcountinhibit_cy_q;
  logic               mcountinhibit_ir_q;
  logic [       63:0] mcycle_q;
  logic [       63:0] minstret_q;

  logic               addr_valid;
  logic               csr_ro;
  logic               csr_write_en;
  logic [   XLEN-1:0] next_val;
  logic               ext_irq_pend;
  logic               soft_irq_pend;
  logic               timer_irq_pend;

  assign csr_write_en = (csr_op_i != CSR_NONE) && csr_we_i && !csr_illegal_o && !trap_valid_i;

  always_comb begin
    csr_rdata_o = '0;
    addr_valid  = 1'b1;
    csr_ro      = 1'b0;

    case (csr_addr_i)
      CSR_MSTATUS: csr_rdata_o = {19'b0, PRIV_M, 3'b0, mpie_q, 3'b0, mie_q, 3'b0};
      CSR_MISA: csr_rdata_o = MISA_RV32E;
      CSR_MIE: csr_rdata_o = {20'b0, meie_q, 3'b0, mtie_q, 3'b0, msie_q, 3'b0};
      CSR_MTVEC: csr_rdata_o = {mtvec_base_q, 1'b0, mtvec_mode_q};
      CSR_MSCRATCH: csr_rdata_o = mscratch_q;
      CSR_MEPC: csr_rdata_o = {mepc_q, 2'b00};
      CSR_MCAUSE: csr_rdata_o = {mcause_q[CAUSE_W-1], 27'b0, mcause_q[CAUSE_W-2:0]};
      CSR_MTVAL: csr_rdata_o = mtval_q;
      CSR_MIP: csr_rdata_o = {20'b0, irq_ext_i, 3'b0, irq_timer_i, 3'b0, irq_soft_i, 3'b0};
      CSR_MHARTID: begin
        csr_rdata_o = HART_ID;
        csr_ro      = 1'b1;
      end
      CSR_MCOUNTINHIBIT: csr_rdata_o = {29'b0, mcountinhibit_ir_q, 1'b0, mcountinhibit_cy_q};
      CSR_MCYCLE: csr_rdata_o = mcycle_q[31:0];
      CSR_MCYCLEH: csr_rdata_o = mcycle_q[63:32];
      CSR_MINSTRET: csr_rdata_o = minstret_q[31:0];
      CSR_MINSTRETH: csr_rdata_o = minstret_q[63:32];
      default: addr_valid = 1'b0;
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
      // mepc, mtval are always written during trap entry, no need to reset
      // TODO: reset mcause to a defined value (currently first trap sets macuse)
      mie_q        <= 1'b0;
      mpie_q       <= 1'b0;
      msie_q       <= 1'b0;
      mtie_q       <= 1'b0;
      meie_q       <= 1'b0;
      mtvec_base_q <= 30'd0;
      mtvec_mode_q <= 1'b0;
    end else begin
      if (trap_valid_i) begin
        mpie_q <= mie_q;
        mie_q  <= 1'b0;
      end else if (mret_valid_i) begin
        mie_q  <= mpie_q;
        mpie_q <= 1'b1;
      end else if (csr_write_en) begin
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
            mtvec_base_q <= next_val[0] ? {next_val[31:6], 4'b0} : next_val[31:2];
            mtvec_mode_q <= next_val[0];
          end
          default: ;
        endcase
      end
    end
  end

  always_ff @(posedge clk_i) begin
    if (trap_valid_i) begin
      mepc_q   <= trap_pc_i;
      mcause_q <= trap_cause_i;
      mtval_q  <= trap_val_i;
    end else if (!mret_valid_i && csr_write_en) begin
      case (csr_addr_i)
        CSR_MSCRATCH: mscratch_q <= next_val;
        CSR_MEPC:     mepc_q <= next_val[31:2];
        CSR_MCAUSE:   mcause_q <= {next_val[XLEN-1], next_val[CAUSE_W-2:0]};
        CSR_MTVAL:    mtval_q <= next_val;
        default:      ;
      endcase
    end
  end

  if (ENABLE_PERF_CSR) begin : gen_perf
    always_ff @(posedge clk_i or negedge rst_ni) begin
      if (!rst_ni) begin
        mcountinhibit_cy_q <= 1'b0;
        mcountinhibit_ir_q <= 1'b0;
        mcycle_q           <= 64'd0;
        minstret_q         <= 64'd0;
      end else begin
        if (csr_write_en && (csr_addr_i == CSR_MCYCLE)) begin
          mcycle_q[31:0] <= next_val;
        end else if (csr_write_en && (csr_addr_i == CSR_MCYCLEH)) begin
          mcycle_q[63:32] <= next_val;
        end else if (!mcountinhibit_cy_q) begin
          mcycle_q <= mcycle_q + 64'd1;
        end

        if (csr_write_en && (csr_addr_i == CSR_MINSTRET)) begin
          minstret_q[31:0] <= next_val;
        end else if (csr_write_en && (csr_addr_i == CSR_MINSTRETH)) begin
          minstret_q[63:32] <= next_val;
        end else if (instr_retire_i && !mcountinhibit_ir_q) begin
          minstret_q <= minstret_q + 64'd1;
        end

        if (!trap_valid_i && !mret_valid_i && csr_write_en && (csr_addr_i == CSR_MCOUNTINHIBIT)) begin
          mcountinhibit_cy_q <= next_val[MCOUNTINHIBIT_CY_BIT];
          mcountinhibit_ir_q <= next_val[MCOUNTINHIBIT_IR_BIT];
        end
      end
    end
  end else begin : gen_no_perf
    assign mcountinhibit_cy_q = 1'b0;
    assign mcountinhibit_ir_q = 1'b0;
    assign mcycle_q           = 64'd0;
    assign minstret_q         = 64'd0;
  end

  assign ext_irq_pend = meie_q && irq_ext_i;
  assign soft_irq_pend = msie_q && irq_soft_i;
  assign timer_irq_pend = mtie_q && irq_timer_i;

  assign irq_pending_o = ext_irq_pend || soft_irq_pend || timer_irq_pend;
  assign irq_valid_o = mie_q && irq_pending_o;
  assign irq_cause_o    = ext_irq_pend ? CAUSE_EXT_IRQ : (soft_irq_pend ? CAUSE_SOFT_IRQ : CAUSE_TIMER_IRQ);

  assign trap_target_o  = (mtvec_mode_q && trap_cause_i[CAUSE_W-1])
                        ? {mtvec_base_q[29:4], trap_cause_i[CAUSE_W-2:0], 2'b00}
                        : {mtvec_base_q, 2'b00};
  assign mepc_o = {mepc_q, 2'b00};
endmodule
