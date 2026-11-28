// IF/ID pipeline register.
//   en    = IF/IDWrite from the hazard detection unit (0 = hold)
//   flush = IF.Flush, turns the instruction into a nop (taken branch/jump)

module if_id_reg (
  input  logic        clk,
  input  logic        rst,
  input  logic        en,
  input  logic        flush,

  input  logic [31:0] if_pc,
  input  logic [31:0] if_instr,

  output logic [31:0] id_pc,
  output logic [31:0] id_instr
);

  import riscv_pkg::*;

  always_ff @(posedge clk) begin
    if (rst) begin
      id_pc    <= 32'd0;
      id_instr <= NOP;
    end else if (en) begin
      if (flush) begin
        id_pc    <= 32'd0;
        id_instr <= NOP;
      end else begin
        id_pc    <= if_pc;
        id_instr <= if_instr;
      end
    end
  end

endmodule
