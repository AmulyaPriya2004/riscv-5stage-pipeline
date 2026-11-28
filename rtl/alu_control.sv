// ALU control. Turns the 2-bit ALUOp from the main control plus the
// funct3 / funct7[5] fields of the instruction into the ALU operation.

module alu_control (
  input  logic [1:0] alu_op,
  input  logic [2:0] funct3,
  input  logic       funct7_5,   // instr[30]
  output logic [3:0] alu_ctrl
);

  import riscv_pkg::*;

  // instr[30] only selects sub (funct3 000, R-type only) and sra/srai (funct3 101)
  logic rtype_alt;
  logic itype_alt;

  assign rtype_alt = funct7_5 && (funct3 == 3'b000 || funct3 == 3'b101);
  assign itype_alt = funct7_5 && (funct3 == 3'b101);

  always_comb begin
    case (alu_op)
      ALUOP_ADD:    alu_ctrl = ALU_ADD;
      ALUOP_BRANCH: alu_ctrl = ALU_SUB;
      ALUOP_RTYPE:  alu_ctrl = {rtype_alt, funct3};
      ALUOP_ITYPE:  alu_ctrl = {itype_alt, funct3};
      default:      alu_ctrl = ALU_ADD;
    endcase
  end

endmodule
