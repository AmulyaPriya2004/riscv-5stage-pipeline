// EX/MEM pipeline register.
//   en = 0 while a memory is not ready (whole pipeline frozen)

module ex_mem_reg (
  input  logic        clk,
  input  logic        rst,
  input  logic        en,

  input  logic [31:0] ex_alu_result,
  input  logic [31:0] ex_store_data,   // rs2 after forwarding
  input  logic [4:0]  ex_rd,
  input  logic [2:0]  ex_funct3,
  input  logic        ex_reg_write,
  input  logic        ex_mem_to_reg,
  input  logic        ex_mem_read,
  input  logic        ex_mem_write,
  input  logic        ex_valid,

  output logic [31:0] mem_alu_result,
  output logic [31:0] mem_store_data,
  output logic [4:0]  mem_rd,
  output logic [2:0]  mem_funct3,
  output logic        mem_reg_write,
  output logic        mem_mem_to_reg,
  output logic        mem_mem_read,
  output logic        mem_mem_write,
  output logic        mem_valid
);

  always_ff @(posedge clk) begin
    if (rst) begin
      mem_alu_result <= 32'd0;
      mem_store_data <= 32'd0;
      mem_rd         <= 5'd0;
      mem_funct3     <= 3'd0;
      mem_reg_write  <= 1'b0;
      mem_mem_to_reg <= 1'b0;
      mem_mem_read   <= 1'b0;
      mem_mem_write  <= 1'b0;
      mem_valid      <= 1'b0;
    end else if (en) begin
      mem_alu_result <= ex_alu_result;
      mem_store_data <= ex_store_data;
      mem_rd         <= ex_rd;
      mem_funct3     <= ex_funct3;
      mem_reg_write  <= ex_reg_write;
      mem_mem_to_reg <= ex_mem_to_reg;
      mem_mem_read   <= ex_mem_read;
      mem_mem_write  <= ex_mem_write;
      mem_valid      <= ex_valid;
    end
  end

endmodule
