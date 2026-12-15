module luna_ahb_if_master
  import luna_pkg::*;
(
    input  logic                  clk,
    input  logic                  rst_n,
    input  logic                  req_valid,
    input  logic       [XLEN-1:0] req_addr,
    output logic                  req_ready,
    input  logic                  flush,
    output logic                  resp_valid,
    output logic       [XLEN-1:0] resp_data,
    output logic                  resp_err,
    input  logic                  resp_ready,
    output logic       [XLEN-1:0] haddr,
    output ahb_trans_e            htrans,
    output logic       [     2:0] hsize,
    output logic       [     2:0] hburst,
    output logic       [     3:0] hprot,
    output logic                  hwrite,
    input  logic       [XLEN-1:0] hrdata,
    input  logic                  hready,
    input  logic                  hresp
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

  assign req_ready = !flush && ((trans_q == HTRANS_IDLE) || hready) && (total_live < 3'd4);
  assign push = !flush && hready && data_active_q && !data_kill_q;
  assign pop = !flush && (fifo_cnt != 3'd0) && resp_ready;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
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
    end else if (flush) begin
      rd_ptr   <= 2'd0;
      wr_ptr   <= 2'd0;
      fifo_cnt <= 3'd0;
      if (hready) begin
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
        fifo_data[wr_ptr] <= hrdata;
        fifo_err[wr_ptr]  <= hresp;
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

      if (hready) begin
        data_active_q <= (trans_q == HTRANS_NONSEQ);
        data_kill_q   <= addr_kill_q;
      end

      if ((trans_q == HTRANS_IDLE) || hready) begin
        if (req_valid && req_ready) begin
          addr_q      <= req_addr;
          trans_q     <= HTRANS_NONSEQ;
          addr_kill_q <= 1'b0;
        end else begin
          trans_q     <= HTRANS_IDLE;
          addr_kill_q <= 1'b0;
        end
      end
    end
  end

  assign haddr      = addr_q;
  assign htrans     = trans_q;
  assign hsize      = 3'b010;
  assign hburst     = 3'b000;
  assign hprot      = 4'b0010;
  assign hwrite     = 1'b0;
  assign resp_valid = (fifo_cnt != 3'd0);
  assign resp_data  = fifo_data[rd_ptr];
  assign resp_err   = fifo_err[rd_ptr];
endmodule
