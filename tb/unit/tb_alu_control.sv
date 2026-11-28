// ALU control unit test: every ALUOp x funct3 x funct7[5] combination.

module tb_alu_control;

  import riscv_pkg::*;

  logic [1:0] alu_op;
  logic [2:0] funct3;
  logic       funct7_5;
  logic [3:0] alu_ctrl;
  logic [3:0] expected;
  int         errors = 0;
  int         checks = 0;

  alu_control dut (
    .alu_op   (alu_op),
    .funct3   (funct3),
    .funct7_5 (funct7_5),
    .alu_ctrl (alu_ctrl)
  );

  // expected operation, written as a table on purpose
  function automatic logic [3:0] expect_op(input logic [1:0] aop, input logic [2:0] f3, input logic f7);
    if (aop == ALUOP_ADD)    return ALU_ADD;
    if (aop == ALUOP_BRANCH) return ALU_SUB;
    case (f3)
      3'b000: return (aop == ALUOP_RTYPE && f7) ? ALU_SUB : ALU_ADD;  // addi has no subi
      3'b001: return ALU_SLL;
      3'b010: return ALU_SLT;
      3'b011: return ALU_SLTU;
      3'b100: return ALU_XOR;
      3'b101: return f7 ? ALU_SRA : ALU_SRL;
      3'b110: return ALU_OR;
      default: return ALU_AND;
    endcase
  endfunction

  initial begin
    for (int aop = 0; aop < 4; aop++) begin
      for (int f3 = 0; f3 < 8; f3++) begin
        for (int f7 = 0; f7 < 2; f7++) begin
          alu_op   = aop[1:0];
          funct3   = f3[2:0];
          funct7_5 = f7[0];
          #1;
          expected = expect_op(alu_op, funct3, funct7_5);
          checks++;
          if (alu_ctrl !== expected) begin
            $display("  ALUOp=%b funct3=%b funct7[5]=%b -> %b, expected %b",
                     alu_op, funct3, funct7_5, alu_ctrl, expected);
            errors++;
          end
        end
      end
    end

    if (errors == 0)
      $display("PASS  tb_alu_control (%0d checks)", checks);
    else
      $display("FAIL  tb_alu_control (%0d errors)", errors);
    $finish;
  end

endmodule
