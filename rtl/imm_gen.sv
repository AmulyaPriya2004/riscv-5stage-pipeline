// Immediate generator. Builds the sign-extended immediate for every
// instruction format (I, S, B, U, J) and picks one based on the opcode.

module imm_gen (
  input  logic [31:0] instr,
  output logic [31:0] imm
);

  import riscv_pkg::*;

  logic [6:0]  opcode;
  logic [31:0] imm_i, imm_s, imm_b, imm_u, imm_j;

  assign opcode = instr[6:0];

  assign imm_i = {{20{instr[31]}}, instr[31:20]};
  assign imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
  assign imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
  assign imm_u = {instr[31:12], 12'd0};
  assign imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

  always_comb begin
    case (opcode)
      OP_IMM, OP_LOAD, OP_JALR: imm = imm_i;
      OP_STORE:                 imm = imm_s;
      OP_BRANCH:                imm = imm_b;
      OP_LUI, OP_AUIPC:         imm = imm_u;
      OP_JAL:                   imm = imm_j;
      default:                  imm = 32'd0;
    endcase
  end

endmodule
