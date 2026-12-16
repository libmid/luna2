module luna_core_top
  import luna_pkg::*;
#(
  parameter logic [XLEN-1:0] RESET_PC = 32'h0000_0000
) (
  input  logic            clk,
  input  logic            rst_n,
  output logic [XLEN-1:0] i_haddr,
  output ahb_trans_e      i_htrans,
  output logic [2:0]      i_hsize,
  output logic [2:0]      i_hburst,
  output logic [3:0]      i_hprot,
  output logic            i_hwrite,
  input  logic [XLEN-1:0] i_hrdata,
  input  logic            i_hready,
  input  logic            i_hresp,
  output logic            illegal
);
  if_id_t          if_id;
  logic            redirect_valid;
  logic [XLEN-1:0] redirect_pc;
  logic [3:0]      rs1_addr;
  logic [XLEN-1:0] rs1_data;
  logic [3:0]      rs2_addr;
  logic [XLEN-1:0] rs2_data;
  logic            rf_wr_en;
  logic [3:0]      rf_wr_addr;
  logic [XLEN-1:0] rf_wr_data;

  luna_if #(
    .RESET_PC(RESET_PC)
  ) u_if (
    .clk           (clk),
    .rst_n         (rst_n),
    .stall         (1'b0),
    .redirect_valid(redirect_valid),
    .redirect_pc   (redirect_pc),
    .if_id         (if_id),
    .i_haddr       (i_haddr),
    .i_htrans      (i_htrans),
    .i_hsize       (i_hsize),
    .i_hburst      (i_hburst),
    .i_hprot       (i_hprot),
    .i_hwrite      (i_hwrite),
    .i_hrdata      (i_hrdata),
    .i_hready      (i_hready),
    .i_hresp       (i_hresp)
  );

  luna_regfile u_regfile (
    .clk     (clk),
    .rst_n   (rst_n),
    .wr_en   (rf_wr_en),
    .wr_addr (rf_wr_addr),
    .wr_data (rf_wr_data),
    .rs1_addr(rs1_addr),
    .rs1_data(rs1_data),
    .rs2_addr(rs2_addr),
    .rs2_data(rs2_data)
  );

  luna_id_ex u_id_ex (
    .if_id         (if_id),
    .rs1_addr      (rs1_addr),
    .rs1_data      (rs1_data),
    .rs2_addr      (rs2_addr),
    .rs2_data      (rs2_data),
    .rf_wr_en      (rf_wr_en),
    .rf_wr_addr    (rf_wr_addr),
    .rf_wr_data    (rf_wr_data),
    .redirect_valid(redirect_valid),
    .redirect_pc   (redirect_pc),
    .illegal       (illegal)
  );
endmodule
