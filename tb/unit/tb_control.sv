// Main control unit test: every supported opcode against the expected
// control signals, plus unsupported opcodes, which must behave as a nop.

module tb_control;

  import riscv_pkg::*;

  logic [6:0] opcode;
  logic       reg_write, mem_read, mem_write, mem_to_reg, alu_src, branch, jal, jalr;
  logic [1:0] alu_op, alu_src_a;
  int         errors = 0;
  int         checks = 0;

  control dut (
    .opcode     (opcode),
    .reg_write  (reg_write),
    .mem_read   (mem_read),
    .mem_write  (mem_write),
    .mem_to_reg (mem_to_reg),
    .alu_src    (alu_src),
    .alu_op     (alu_op),
    .branch     (branch),
    .alu_src_a  (alu_src_a),
    .jal        (jal),
    .jalr       (jalr)
  );

  // expected: reg_write mem_read mem_write mem_to_reg alu_src alu_op branch alu_src_a jal jalr
  task check(input string name, input logic [6:0] op,
             input logic e_rw, input logic e_mr, input logic e_mw, input logic e_m2r,
             input logic e_src, input logic [1:0] e_aop, input logic e_br,
             input logic [1:0] e_srca, input logic e_jal, input logic e_jalr);
    logic [12:0] got, want;
    opcode = op;
    #1;
    got  = {reg_write, mem_read, mem_write, mem_to_reg, alu_src, alu_op, branch, alu_src_a, jal, jalr};
    want = {e_rw, e_mr, e_mw, e_m2r, e_src, e_aop, e_br, e_srca, e_jal, e_jalr};
    checks++;
    if (got !== want) begin
      $display("  %-8s got %b, expected %b", name, got, want);
      errors++;
    end
  endtask

  initial begin
    //                                 rw mr mw m2r src aluop         br srca        jal jalr
    check("R-type", OP_REG,             1, 0, 0, 0,  0,  ALUOP_RTYPE,  0, SRC_A_RS1,  0,  0);
    check("I-type", OP_IMM,             1, 0, 0, 0,  1,  ALUOP_ITYPE,  0, SRC_A_RS1,  0,  0);
    check("load",   OP_LOAD,            1, 1, 0, 1,  1,  ALUOP_ADD,    0, SRC_A_RS1,  0,  0);
    check("store",  OP_STORE,           0, 0, 1, 0,  1,  ALUOP_ADD,    0, SRC_A_RS1,  0,  0);
    check("branch", OP_BRANCH,          0, 0, 0, 0,  0,  ALUOP_BRANCH, 1, SRC_A_RS1,  0,  0);
    check("jal",    OP_JAL,             1, 0, 0, 0,  0,  ALUOP_ADD,    0, SRC_A_RS1,  1,  0);
    check("jalr",   OP_JALR,            1, 0, 0, 0,  0,  ALUOP_ADD,    0, SRC_A_RS1,  0,  1);
    check("lui",    OP_LUI,             1, 0, 0, 0,  1,  ALUOP_ADD,    0, SRC_A_ZERO, 0,  0);
    check("auipc",  OP_AUIPC,           1, 0, 0, 0,  1,  ALUOP_ADD,    0, SRC_A_PC,   0,  0);

    // unsupported -> nop (nothing is written, no memory access, no jump)
    check("fence",  7'b0001111,         0, 0, 0, 0,  0,  ALUOP_ADD,    0, SRC_A_RS1,  0,  0);
    check("system", 7'b1110011,         0, 0, 0, 0,  0,  ALUOP_ADD,    0, SRC_A_RS1,  0,  0);
    check("zero",   7'b0000000,         0, 0, 0, 0,  0,  ALUOP_ADD,    0, SRC_A_RS1,  0,  0);
    check("ones",   7'b1111111,         0, 0, 0, 0,  0,  ALUOP_ADD,    0, SRC_A_RS1,  0,  0);

    // all other opcodes must also be a nop
    for (int i = 0; i < 128; i++) begin
      logic [6:0] o;
      o = i[6:0];
      if (o != OP_REG && o != OP_IMM && o != OP_LOAD && o != OP_STORE && o != OP_BRANCH &&
          o != OP_JAL && o != OP_JALR && o != OP_LUI && o != OP_AUIPC)
        check("other", o,               0, 0, 0, 0,  0,  ALUOP_ADD,    0, SRC_A_RS1,  0,  0);
    end

    if (errors == 0)
      $display("PASS  tb_control (%0d checks)", checks);
    else
      $display("FAIL  tb_control (%0d errors)", errors);
    $finish;
  end

endmodule
