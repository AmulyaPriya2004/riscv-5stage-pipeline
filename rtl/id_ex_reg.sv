// ID/EX pipeline register.
//   en     = 0 while a memory is not ready (whole pipeline frozen)
//   bubble = the "0" mux in front of ID/EX in the book's figure: the
//            hazard detection unit sets all control signals to zero, so
//            the instruction behaves as a nop
//
// Control signals are grouped like in the book: WB (reg_write, mem_to_reg),
// M (mem_read, mem_write) and EX (alu_src, alu_op, ...).

module id_ex_reg (
  input  logic        clk,
  input  logic        rst,
  input  logic        en,
  input  logic        bubble,

  // data
  input  logic [31:0] id_pc,
  input  logic [31:0] id_rs1_data,
  input  logic [31:0] id_rs2_data,
  input  logic [31:0] id_imm,
  input  logic [4:0]  id_rs1,
  input  logic [4:0]  id_rs2,
  input  logic [4:0]  id_rd,
  input  logic [2:0]  id_funct3,
  input  logic        id_funct7_5,
  // WB control
  input  logic        id_reg_write,
  input  logic        id_mem_to_reg,
  // M control
  input  logic        id_mem_read,
  input  logic        id_mem_write,
  // EX control
  input  logic        id_alu_src,
  input  logic [1:0]  id_alu_op,
  input  logic [1:0]  id_alu_src_a,
  input  logic        id_link,        // jal/jalr: rd = pc + 4
  input  logic        id_valid,       // real instruction (0 = bubble), for counting

  output logic [31:0] ex_pc,
  output logic [31:0] ex_rs1_data,
  output logic [31:0] ex_rs2_data,
  output logic [31:0] ex_imm,
  output logic [4:0]  ex_rs1,
  output logic [4:0]  ex_rs2,
  output logic [4:0]  ex_rd,
  output logic [2:0]  ex_funct3,
  output logic        ex_funct7_5,
  output logic        ex_reg_write,
  output logic        ex_mem_to_reg,
  output logic        ex_mem_read,
  output logic        ex_mem_write,
  output logic        ex_alu_src,
  output logic [1:0]  ex_alu_op,
  output logic [1:0]  ex_alu_src_a,
  output logic        ex_link,
  output logic        ex_valid
);

  // data part
  always_ff @(posedge clk) begin
    if (rst) begin
      ex_pc       <= 32'd0;
      ex_rs1_data <= 32'd0;
      ex_rs2_data <= 32'd0;
      ex_imm      <= 32'd0;
      ex_rs1      <= 5'd0;
      ex_rs2      <= 5'd0;
      ex_rd       <= 5'd0;
      ex_funct3   <= 3'd0;
      ex_funct7_5 <= 1'b0;
    end else if (en) begin
      ex_pc       <= id_pc;
      ex_rs1_data <= id_rs1_data;
      ex_rs2_data <= id_rs2_data;
      ex_imm      <= id_imm;
      ex_rs1      <= id_rs1;
      ex_rs2      <= id_rs2;
      ex_rd       <= id_rd;
      ex_funct3   <= id_funct3;
      ex_funct7_5 <= id_funct7_5;
    end
  end

  // control part
  always_ff @(posedge clk) begin
    if (rst || (en && bubble)) begin
      ex_reg_write  <= 1'b0;
      ex_mem_to_reg <= 1'b0;
      ex_mem_read   <= 1'b0;
      ex_mem_write  <= 1'b0;
      ex_alu_src    <= 1'b0;
      ex_alu_op     <= 2'd0;
      ex_alu_src_a  <= 2'd0;
      ex_link       <= 1'b0;
      ex_valid      <= 1'b0;
    end else if (en) begin
      ex_reg_write  <= id_reg_write;
      ex_mem_to_reg <= id_mem_to_reg;
      ex_mem_read   <= id_mem_read;
      ex_mem_write  <= id_mem_write;
      ex_alu_src    <= id_alu_src;
      ex_alu_op     <= id_alu_op;
      ex_alu_src_a  <= id_alu_src_a;
      ex_link       <= id_link;
      ex_valid      <= id_valid;
    end
  end

endmodule
