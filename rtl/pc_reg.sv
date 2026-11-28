// Program counter. Holds its value when pc_write is low
// (PCWrite from the hazard detection unit).

module pc_reg #(
  parameter logic [31:0] RESET_PC = 32'h0000_0000
) (
  input  logic        clk,
  input  logic        rst,
  input  logic        pc_write,
  input  logic [31:0] next_pc,
  output logic [31:0] pc
);

  always_ff @(posedge clk) begin
    if (rst)
      pc <= RESET_PC;
    else if (pc_write)
      pc <= next_pc;
  end

endmodule
