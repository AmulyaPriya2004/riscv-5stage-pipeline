// Constants shared by the whole core.

package riscv_pkg;

  // RV32I opcodes
  localparam logic [6:0] OP_LUI    = 7'b0110111;
  localparam logic [6:0] OP_AUIPC  = 7'b0010111;
  localparam logic [6:0] OP_JAL    = 7'b1101111;
  localparam logic [6:0] OP_JALR   = 7'b1100111;
  localparam logic [6:0] OP_BRANCH = 7'b1100011;
  localparam logic [6:0] OP_LOAD   = 7'b0000011;
  localparam logic [6:0] OP_STORE  = 7'b0100011;
  localparam logic [6:0] OP_IMM    = 7'b0010011;
  localparam logic [6:0] OP_REG    = 7'b0110011;

  // ALUOp, from the main control to the ALU control (book: 00, 01, 10).
  // 11 is added for the I-type ALU instructions.
  localparam logic [1:0] ALUOP_ADD    = 2'b00;  // loads, stores, lui, auipc
  localparam logic [1:0] ALUOP_BRANCH = 2'b01;  // branches (subtract)
  localparam logic [1:0] ALUOP_RTYPE  = 2'b10;  // look at funct3 / funct7
  localparam logic [1:0] ALUOP_ITYPE  = 2'b11;  // look at funct3

  // ALU control lines (output of the ALU control).
  // The low 3 bits are the same as funct3 and bit 3 is funct7[5].
  localparam logic [3:0] ALU_ADD  = 4'b0000;
  localparam logic [3:0] ALU_SUB  = 4'b1000;
  localparam logic [3:0] ALU_SLL  = 4'b0001;
  localparam logic [3:0] ALU_SLT  = 4'b0010;
  localparam logic [3:0] ALU_SLTU = 4'b0011;
  localparam logic [3:0] ALU_XOR  = 4'b0100;
  localparam logic [3:0] ALU_SRL  = 4'b0101;
  localparam logic [3:0] ALU_SRA  = 4'b1101;
  localparam logic [3:0] ALU_OR   = 4'b0110;
  localparam logic [3:0] ALU_AND  = 4'b0111;

  // ALU operand A select (not in the book, needed for lui / auipc)
  localparam logic [1:0] SRC_A_RS1  = 2'd0;
  localparam logic [1:0] SRC_A_PC   = 2'd1;  // auipc
  localparam logic [1:0] SRC_A_ZERO = 2'd2;  // lui

  // ForwardA / ForwardB mux select (same encoding as the book)
  localparam logic [1:0] FWD_NONE = 2'b00;  // value from ID/EX (register file)
  localparam logic [1:0] FWD_WB   = 2'b01;  // value from MEM/WB
  localparam logic [1:0] FWD_MEM  = 2'b10;  // value from EX/MEM

  // addi x0, x0, 0
  localparam logic [31:0] NOP = 32'h0000_0013;

endpackage
