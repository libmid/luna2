module luna_core_top
  import luna_pkg::*;
#(
    parameter logic [XLEN-1:0] RESET_PC = 32'h0000_0000
) (
    input  logic                  clk_i,
    input  logic                  rst_ni,
    output logic       [XLEN-1:0] i_haddr_o,
    output ahb_trans_e            i_htrans_o,
    output logic       [     2:0] i_hsize_o,
    output logic       [     2:0] i_hburst_o,
    output logic       [     3:0] i_hprot_o,
    output logic                  i_hwrite_o,
    input  logic       [XLEN-1:0] i_hrdata_i,
    input  logic                  i_hready_i,
    input  logic                  i_hresp_i,
    output logic                  illegal_o
);
  if_id_t            if_id;
  logic              redirect_valid;
  logic   [XLEN-1:0] redirect_pc;
  logic   [     3:0] rs1_addr;
  logic   [XLEN-1:0] rs1_data;
  logic   [     3:0] rs2_addr;
  logic   [XLEN-1:0] rs2_data;
  logic              rf_wr_en;
  logic   [     3:0] rf_wr_addr;
  logic   [XLEN-1:0] rf_wr_data;

  luna_if #(
      .RESET_PC(RESET_PC)
  ) u_if (
      .clk_i           (clk_i),
      .rst_ni          (rst_ni),
      .stall_i         (1'b0),
      .redirect_valid_i(redirect_valid),
      .redirect_pc_i   (redirect_pc),
      .if_id_o         (if_id),
      .i_haddr_o       (i_haddr_o),
      .i_htrans_o      (i_htrans_o),
      .i_hsize_o       (i_hsize_o),
      .i_hburst_o      (i_hburst_o),
      .i_hprot_o       (i_hprot_o),
      .i_hwrite_o      (i_hwrite_o),
      .i_hrdata_i      (i_hrdata_i),
      .i_hready_i      (i_hready_i),
      .i_hresp_i       (i_hresp_i)
  );

  luna_regfile u_regfile (
      .clk_i     (clk_i),
      .rst_ni    (rst_ni),
      .wr_en_i   (rf_wr_en),
      .wr_addr_i (rf_wr_addr),
      .wr_data_i (rf_wr_data),
      .rs1_addr_i(rs1_addr),
      .rs1_data_o(rs1_data),
      .rs2_addr_i(rs2_addr),
      .rs2_data_o(rs2_data)
  );

  luna_id_ex u_id_ex (
      .if_id_i         (if_id),
      .rs1_addr_o      (rs1_addr),
      .rs1_data_i      (rs1_data),
      .rs2_addr_o      (rs2_addr),
      .rs2_data_i      (rs2_data),
      .rf_wr_en_o      (rf_wr_en),
      .rf_wr_addr_o    (rf_wr_addr),
      .rf_wr_data_o    (rf_wr_data),
      .redirect_valid_o(redirect_valid),
      .redirect_pc_o   (redirect_pc),
      .illegal_o       (illegal_o)
  );
endmodule
