// Main control unit ("Control" in the ID stage of the book's datapath).
// Looks only at the opcode. The ALU operation itself is decided later
// by the ALU control in EX, using ALUOp and funct3/funct7.
//
// An opcode it does not recognize (fence, ecall, ebreak, csr, ...) leaves
// all signals inactive, so the instruction behaves like a nop. Only the
// opcode is checked: an M-extension instruction such as mul has the same
// opcode as add and runs as the base instruction (see docs/instruction_set.md).

module control (
  input  logic [6:0] opcode,

  // signals from the book
  output logic       reg_write,   // RegWrite
  output logic       mem_read,    // MemRead
  output logic       mem_write,   // MemWrite
  output logic       mem_to_reg,  // MemtoReg
  output logic       alu_src,     // ALUSrc: 0 = rs2, 1 = immediate
  output logic [1:0] alu_op,      // ALUOp
  output logic       branch,      // Branch

  // extra signals for the rest of RV32I
  output logic [1:0] alu_src_a,   // rs1 / pc (auipc) / zero (lui)
  output logic       jal,
  output logic       jalr
);

  import riscv_pkg::*;

  always_comb begin
    reg_write  = 1'b0;
    mem_read   = 1'b0;
    mem_write  = 1'b0;
    mem_to_reg = 1'b0;
    alu_src    = 1'b0;
    alu_op     = ALUOP_ADD;
    branch     = 1'b0;
    alu_src_a  = SRC_A_RS1;
    jal        = 1'b0;
    jalr       = 1'b0;

    case (opcode)
      OP_REG: begin
        reg_write = 1'b1;
        alu_op    = ALUOP_RTYPE;
      end

      OP_IMM: begin
        reg_write = 1'b1;
        alu_src   = 1'b1;
        alu_op    = ALUOP_ITYPE;
      end

      OP_LOAD: begin
        reg_write  = 1'b1;
        mem_read   = 1'b1;
        mem_to_reg = 1'b1;
        alu_src    = 1'b1;
      end

      OP_STORE: begin
        mem_write = 1'b1;
        alu_src   = 1'b1;
      end

      OP_BRANCH: begin
        branch = 1'b1;
        alu_op = ALUOP_BRANCH;  // the compare is done in ID, the ALU result is unused
      end

      OP_JAL: begin
        reg_write = 1'b1;
        jal       = 1'b1;
      end

      OP_JALR: begin
        reg_write = 1'b1;
        jalr      = 1'b1;
      end

      OP_LUI: begin
        reg_write = 1'b1;
        alu_src   = 1'b1;
        alu_src_a = SRC_A_ZERO;
      end

      OP_AUIPC: begin
        reg_write = 1'b1;
        alu_src   = 1'b1;
        alu_src_a = SRC_A_PC;
      end

      default: ;
    endcase
  end

endmodule
