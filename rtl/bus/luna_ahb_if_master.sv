module luna_ahb_if_master
  import luna_pkg::*;
// TODO: Should probably tie HMASTLOCK and i_hwdata_o to 0
(
    input  logic                  clk_i,
    input  logic                  rst_ni,
    input  logic                  req_valid_i,
    input  logic       [XLEN-1:0] req_addr_i,
    output logic                  req_ready_o,
    input  logic                  flush_i,
    input  logic                  flush_req_i,
    output logic                  resp_valid_o,
    output logic       [XLEN-1:0] resp_data_o,
    output logic                  resp_err_o,
    input  logic                  resp_ready_i,
    output logic                  idle_o,
    output logic       [XLEN-1:0] haddr_o,
    output ahb_trans_e            htrans_o,
    output logic       [     2:0] hsize_o,
    output logic       [     2:0] hburst_o,
    output logic       [     3:0] hprot_o,
    output logic                  hwrite_o,
    input  logic       [XLEN-1:0] hrdata_i,
    input  logic                  hready_i,
    input  logic                  hresp_i
);
  // NOTE: Annotations for future me
  // Case 1: Steady state (resp_ready_i = 1)
  //   T  : Addr(A) Data(-) Fifo(-)        -> Out(-)
  //   T+1: Addr(B) Data(A) Fifo(-)        -> Out(A) bypass
  //   T+2: Addr(C) Data(B) Fifo(-)        -> Out(B) bypass
  //
  // Case 2: Stall (resp_ready_i = 0)
  //   T  : Addr(N+1) Data(N)   Fifo(-)
  //   T+1: Addr(-)   Data(N+1) Fifo(N)
  //   T+2: Addr(-)   Data(-)   Fifo(N, N+1)
  //
  // Case 3: Release from stall (resp_ready_i = 0 -> 1)
  //   T  : Addr(-)   Data(-) Fifo(N, N+1) -> Out(N)
  //   T+1: Addr(M)   Data(-) Fifo(N+1)    -> Out(N+1)
  //   T+2: Addr(M+1) Data(M) Fifo(-)      -> Out(M) bypass
  //
  // Case 4: Flush (flush_i = 1, flush_req_i = 1, hready_i = 1, req_addr = X)
  //   T  : Addr(old) Data(old)   Fifo(any) -> Fifo(-)
  //   T+1: Addr(X)   Data(kill)  Fifo(-)   -> Out(-)
  //   T+2: Addr(X+4) Data(X)     Fifo(-)   -> Out(X) bypass

  logic       [XLEN-1:0] addr_q;
  ahb_trans_e            trans_q;
  logic                  addr_kill_q;
  logic                  data_active_q;
  logic                  data_kill_q;

  logic       [XLEN-1:0] fifo_data     [0:1];
  logic                  fifo_err      [0:1];
  logic                  rd_ptr;
  logic                  wr_ptr;
  logic       [     1:0] fifo_cnt;

  logic       [     2:0] total_live;
  logic                  fifo_empty;
  logic                  data_ret;
  logic                  bypass;
  logic                  push;
  logic                  pop;
  logic                  consumed;

  assign total_live = {1'b0, fifo_cnt}
                    + {2'b0, (data_active_q && !data_kill_q)}
                    + {2'b0, ((trans_q == HTRANS_NONSEQ) && !addr_kill_q)};

  assign fifo_empty = (fifo_cnt == 2'd0);
  assign data_ret = !flush_i && hready_i && data_active_q && !data_kill_q;
  assign bypass = fifo_empty && data_ret && resp_ready_i;
  assign push = data_ret && !bypass;
  assign pop = !flush_i && !fifo_empty && resp_ready_i;
  assign consumed = pop || bypass;

  assign req_ready_o = ((trans_q == HTRANS_IDLE) || hready_i)
                     && (flush_i ? flush_req_i : ((total_live - {2'b0, consumed}) < 3'd2));

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      addr_q        <= '0;
      trans_q       <= HTRANS_IDLE;
      addr_kill_q   <= 1'b0;
      data_active_q <= 1'b0;
      data_kill_q   <= 1'b0;
      rd_ptr        <= 1'b0;
      wr_ptr        <= 1'b0;
      fifo_cnt      <= 2'd0;
      for (int idx = 0; idx < 2; idx++) begin
        fifo_data[idx] <= '0;
        fifo_err[idx]  <= 1'b0;
      end
    end else if (flush_i) begin
      rd_ptr   <= 1'b0;
      wr_ptr   <= 1'b0;
      fifo_cnt <= 2'd0;
      if (hready_i) begin
        data_active_q <= (trans_q == HTRANS_NONSEQ);
        data_kill_q   <= (trans_q == HTRANS_NONSEQ);
      end else begin
        data_kill_q <= data_kill_q || data_active_q;
      end
      if ((trans_q == HTRANS_IDLE) || hready_i) begin
        if (flush_req_i) begin
          addr_q      <= req_addr_i;
          trans_q     <= HTRANS_NONSEQ;
          addr_kill_q <= 1'b0;
        end else begin
          trans_q     <= HTRANS_IDLE;
          addr_kill_q <= 1'b0;
        end
      end else begin
        addr_kill_q <= addr_kill_q || (trans_q == HTRANS_NONSEQ);
      end
    end else begin
      if (push) begin
        fifo_data[wr_ptr] <= hrdata_i;
        fifo_err[wr_ptr]  <= hresp_i;
        wr_ptr            <= !wr_ptr;
      end
      if (pop) begin
        rd_ptr <= !rd_ptr;
      end
      unique case ({
        push, pop
      })
        2'b10:   fifo_cnt <= fifo_cnt + 2'd1;
        2'b01:   fifo_cnt <= fifo_cnt - 2'd1;
        default: fifo_cnt <= fifo_cnt;
      endcase

      if (hready_i) begin
        data_active_q <= (trans_q == HTRANS_NONSEQ);
        data_kill_q   <= addr_kill_q;
      end

      if ((trans_q == HTRANS_IDLE) || hready_i) begin
        if (req_valid_i && req_ready_o) begin
          addr_q      <= req_addr_i;
          trans_q     <= HTRANS_NONSEQ;
          addr_kill_q <= 1'b0;
        end else begin
          trans_q     <= HTRANS_IDLE;
          addr_kill_q <= 1'b0;
        end
      end
    end
  end

  assign haddr_o      = addr_q;
  assign htrans_o     = trans_q;
  assign hsize_o      = HSIZE_WORD;
  assign hburst_o     = HBURST_SINGLE;
  assign hprot_o      = HPROT_INSTR;
  assign hwrite_o     = 1'b0;
  assign resp_valid_o = !fifo_empty || data_ret;
  assign resp_data_o  = fifo_empty ? hrdata_i : fifo_data[rd_ptr];
  assign resp_err_o   = fifo_empty ? hresp_i : fifo_err[rd_ptr];
  assign idle_o       = (trans_q == HTRANS_IDLE) && !data_active_q;
endmodule
