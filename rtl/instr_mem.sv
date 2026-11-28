// Instruction memory with a simple request/ready handshake.
//
// Protocol (same for data memory):
//  - the core raises req and keeps addr stable until ready is high
//  - ready goes high WAIT_STATES cycles after req goes high
//  - rdata is valid in the cycle where ready is high
//
// With WAIT_STATES = 0 the memory answers in the same cycle.
// The contents are loaded by the testbench with $readmemh.

module instr_mem #(
  parameter int DEPTH       = 1024,  // in 32-bit words
  parameter int WAIT_STATES = 0
) (
  input  logic        clk,
  input  logic        rst,

  input  logic        req,
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [31:0] addr,          // only the word index bits are used
  /* verilator lint_on UNUSEDSIGNAL */
  output logic [31:0] rdata,
  output logic        ready
);

  localparam int AW = $clog2(DEPTH);

  /* verilator lint_off UNDRIVEN */
  logic [31:0] mem [0:DEPTH-1];      // filled by the testbench
  /* verilator lint_on UNDRIVEN */
  logic [7:0]  wait_count;

  // count the cycles a request has been waiting
  always_ff @(posedge clk) begin
    if (rst || !req || ready)
      wait_count <= 8'd0;
    else
      wait_count <= wait_count + 8'd1;
  end

  assign ready = req && (wait_count == WAIT_STATES[7:0]);
  assign rdata = mem[addr[AW+1:2]];

endmodule
