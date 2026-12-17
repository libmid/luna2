module luna_lsu
  import luna_pkg::*;
(
    input  logic                  clk_i,
    input  logic                  rst_ni,
    input  logic                  req_valid_i,
    input  logic                  req_write_i,
    input  lsu_op_e               req_op_i,
    input  logic       [XLEN-1:0] req_addr_i,
    input  logic       [XLEN-1:0] req_wdata_i,
    output logic                  busy_o,
    output logic                  resp_valid_o,
    output logic       [XLEN-1:0] resp_rdata_o,
    output logic                  resp_err_o,
    output logic                  resp_misaligned_o,
    output logic       [XLEN-1:0] haddr_o,
    output ahb_trans_e            htrans_o,
    output ahb_size_e             hsize_o,
    output logic       [     2:0] hburst_o,
    output logic       [     3:0] hprot_o,
    output logic                  hwrite_o,
    output logic       [XLEN-1:0] hwdata_o,
    input  logic       [XLEN-1:0] hrdata_i,
    input  logic                  hready_i,
    input  logic                  hresp_i
);
  typedef enum logic [1:0] {
    LSU_IDLE,
    LSU_ADDR,
    LSU_DATA
  } lsu_state_e;

  lsu_state_e            state_q;
  logic       [XLEN-1:0] addr_q;
  ahb_trans_e            trans_q;
  ahb_size_e             size_q;
  logic                  write_q;
  logic       [XLEN-1:0] wdata_q;
  lsu_op_e               op_q;
  logic       [     1:0] off_q;

  logic                  resp_valid_q;
  logic       [XLEN-1:0] resp_rdata_q;
  logic                  resp_err_q;
  logic                  resp_misaligned_q;

  logic                  req_misaligned;
  ahb_size_e             req_size;
  logic       [XLEN-1:0] req_wdata_aligned;
  logic       [     7:0] byte_lane;
  logic       [    15:0] half_lane;
  logic       [XLEN-1:0] aligned_rdata;

  // Prep data
  always_comb begin
    req_misaligned = 1'b0;
    case (req_op_i)
      LSU_HALF, LSU_HALFU: req_misaligned = req_addr_i[0];
      LSU_WORD:            req_misaligned = (req_addr_i[1:0] != 2'b00);
      default:             req_misaligned = 1'b0;
    endcase

    case (req_op_i)
      LSU_BYTE, LSU_BYTEU: req_size = HSIZE_BYTE;
      LSU_HALF, LSU_HALFU: req_size = HSIZE_HALF;
      default:             req_size = HSIZE_WORD;
    endcase

    case (req_size)
      HSIZE_BYTE: req_wdata_aligned = {4{req_wdata_i[7:0]}};
      HSIZE_HALF: req_wdata_aligned = {2{req_wdata_i[15:0]}};
      default:    req_wdata_aligned = req_wdata_i;
    endcase
  end

  // Read data
  always_comb begin
    case (off_q)
      2'b00:   byte_lane = hrdata_i[7:0];
      2'b01:   byte_lane = hrdata_i[15:8];
      2'b10:   byte_lane = hrdata_i[23:16];
      default: byte_lane = hrdata_i[31:24];
    endcase

    half_lane = off_q[1] ? hrdata_i[31:16] : hrdata_i[15:0];

    case (op_q)
      LSU_BYTE:  aligned_rdata = {{24{byte_lane[7]}}, byte_lane};
      LSU_BYTEU: aligned_rdata = {24'b0, byte_lane};
      LSU_HALF:  aligned_rdata = {{16{half_lane[15]}}, half_lane};
      LSU_HALFU: aligned_rdata = {16'b0, half_lane};
      default:   aligned_rdata = hrdata_i;
    endcase
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      state_q           <= LSU_IDLE;
      addr_q            <= '0;
      trans_q           <= HTRANS_IDLE;
      size_q            <= HSIZE_WORD;
      write_q           <= 1'b0;
      wdata_q           <= '0;
      op_q              <= LSU_NONE;
      off_q             <= 2'b00;
      resp_valid_q      <= 1'b0;
      resp_rdata_q      <= '0;
      resp_err_q        <= 1'b0;
      resp_misaligned_q <= 1'b0;
    end else begin
      resp_valid_q      <= 1'b0;
      resp_err_q        <= 1'b0;
      resp_misaligned_q <= 1'b0;

      case (state_q)
        LSU_IDLE: begin
          if (req_valid_i) begin
            if (req_misaligned) begin
              resp_valid_q      <= 1'b1;
              resp_misaligned_q <= 1'b1;
            end else begin
              state_q <= LSU_ADDR;
              addr_q  <= req_addr_i;
              trans_q <= HTRANS_NONSEQ;
              size_q  <= req_size;
              write_q <= req_write_i;
              wdata_q <= req_wdata_aligned;
              op_q    <= req_op_i;
              off_q   <= req_addr_i[1:0];
            end
          end
        end
        LSU_ADDR: begin
          if (hready_i) begin
            trans_q <= HTRANS_IDLE;
            state_q <= LSU_DATA;
          end
        end
        LSU_DATA: begin
          if (hready_i) begin
            state_q      <= LSU_IDLE;
            resp_valid_q <= 1'b1;
            resp_err_q   <= hresp_i;
            if (!write_q) begin
              resp_rdata_q <= aligned_rdata;
            end
          end
        end
        default: state_q <= LSU_IDLE;
      endcase
    end
  end

  assign busy_o            = (state_q != LSU_IDLE);
  assign resp_valid_o      = resp_valid_q;
  assign resp_rdata_o      = resp_rdata_q;
  assign resp_err_o        = resp_err_q;
  assign resp_misaligned_o = resp_misaligned_q;
  assign haddr_o           = addr_q;
  assign htrans_o          = trans_q;
  assign hsize_o           = size_q;
  assign hburst_o          = HBURST_SINGLE;
  assign hprot_o           = HPROT_DATA;
  assign hwrite_o          = write_q;
  assign hwdata_o          = wdata_q;
endmodule
