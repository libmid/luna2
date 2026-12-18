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
  logic       [XLEN-1:0] addr_q;
  ahb_trans_e            trans_q;
  logic                  addr_kill_q;
  logic                  data_active_q;
  logic                  data_kill_q;

  logic       [XLEN-1:0] fifo_data     [0:3];
  logic                  fifo_err      [0:3];
  logic       [     1:0] rd_ptr;
  logic       [     1:0] wr_ptr;
  logic       [     2:0] fifo_cnt;

  logic       [     2:0] total_live;
  logic                  push;
  logic                  pop;

  assign total_live = fifo_cnt
                    + {2'b0, (data_active_q && !data_kill_q)}
                    + {2'b0, ((trans_q == HTRANS_NONSEQ) && !addr_kill_q)};

  assign req_ready_o = !flush_i && ((trans_q == HTRANS_IDLE) || hready_i) && (total_live < 3'd4);
  assign push = !flush_i && hready_i && data_active_q && !data_kill_q;
  assign pop = !flush_i && (fifo_cnt != 3'd0) && resp_ready_i;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      addr_q        <= '0;
      trans_q       <= HTRANS_IDLE;
      addr_kill_q   <= 1'b0;
      data_active_q <= 1'b0;
      data_kill_q   <= 1'b0;
      rd_ptr        <= 2'd0;
      wr_ptr        <= 2'd0;
      fifo_cnt      <= 3'd0;
      for (int idx = 0; idx < 4; idx++) begin
        fifo_data[idx] <= '0;
        fifo_err[idx]  <= 1'b0;
      end
    end else if (flush_i) begin
      rd_ptr   <= 2'd0;
      wr_ptr   <= 2'd0;
      fifo_cnt <= 3'd0;
      if (hready_i) begin
        data_active_q <= (trans_q == HTRANS_NONSEQ);
        data_kill_q   <= (trans_q == HTRANS_NONSEQ);
        trans_q       <= HTRANS_IDLE;
        addr_kill_q   <= 1'b0;
      end else begin
        addr_kill_q <= addr_kill_q || (trans_q == HTRANS_NONSEQ);
        data_kill_q <= data_kill_q || data_active_q;
      end
    end else begin
      if (push) begin
        fifo_data[wr_ptr] <= hrdata_i;
        fifo_err[wr_ptr]  <= hresp_i;
        wr_ptr            <= wr_ptr + 2'd1;
      end
      if (pop) begin
        rd_ptr <= rd_ptr + 2'd1;
      end
      unique case ({
        push, pop
      })
        2'b10:   fifo_cnt <= fifo_cnt + 3'd1;
        2'b01:   fifo_cnt <= fifo_cnt - 3'd1;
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
  assign resp_valid_o = (fifo_cnt != 3'd0);
  assign resp_data_o  = fifo_data[rd_ptr];
  assign resp_err_o   = fifo_err[rd_ptr];
  assign idle_o       = (trans_q == HTRANS_IDLE) && !data_active_q;
endmodule
