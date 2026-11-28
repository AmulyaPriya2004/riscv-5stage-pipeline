// MEM/WB pipeline register.
//   en = 0 while a memory is not ready (whole pipeline frozen)

module mem_wb_reg (
  input  logic        clk,
  input  logic        rst,
  input  logic        en,

  input  logic [31:0] mem_alu_result,
  input  logic [31:0] mem_load_data,
  input  logic [4:0]  mem_rd,
  input  logic        mem_reg_write,
  input  logic        mem_mem_to_reg,
  input  logic        mem_valid,

  output logic [31:0] wb_alu_result,
  output logic [31:0] wb_load_data,
  output logic [4:0]  wb_rd,
  output logic        wb_reg_write,
  output logic        wb_mem_to_reg,
  output logic        wb_valid
);

  always_ff @(posedge clk) begin
    if (rst) begin
      wb_alu_result <= 32'd0;
      wb_load_data  <= 32'd0;
      wb_rd         <= 5'd0;
      wb_reg_write  <= 1'b0;
      wb_mem_to_reg <= 1'b0;
      wb_valid      <= 1'b0;
    end else if (en) begin
      wb_alu_result <= mem_alu_result;
      wb_load_data  <= mem_load_data;
      wb_rd         <= mem_rd;
      wb_reg_write  <= mem_reg_write;
      wb_mem_to_reg <= mem_mem_to_reg;
      wb_valid      <= mem_valid;
    end
  end

endmodule
