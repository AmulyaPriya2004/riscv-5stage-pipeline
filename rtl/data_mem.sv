// Data memory with byte enables and the same req/ready handshake as
// the instruction memory (see instr_mem.sv).
//
//  - read:  rdata is valid in the cycle where ready is high (garbage in
//           every other cycle, on purpose)
//  - write: the write happens on the clock edge at the end of the
//           cycle where ready is high

module data_mem #(
  parameter int DEPTH       = 1024,  // in 32-bit words
  parameter int WAIT_STATES = 0
) (
  input  logic        clk,
  input  logic        rst,

  input  logic        req,
  input  logic        we,
  input  logic [3:0]  be,
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [31:0] addr,          // only the word index bits are used
  /* verilator lint_on UNUSEDSIGNAL */
  input  logic [31:0] wdata,
  output logic [31:0] rdata,
  output logic        ready
);

  localparam int AW = $clog2(DEPTH);

  logic [31:0]   mem [0:DEPTH-1];
  int            wait_count;
  logic [AW-1:0] index;

  assign index = addr[AW+1:2];

  always_ff @(posedge clk) begin
    if (rst || !req || ready)
      wait_count <= 0;
    else
      wait_count <= wait_count + 1;
  end

  assign ready = req && (wait_count == WAIT_STATES);
  assign rdata = ready ? mem[index] : 32'hBADBAD00;

  always_ff @(posedge clk) begin
    if (req && we && ready) begin
      if (be[0]) mem[index][7:0]   <= wdata[7:0];
      if (be[1]) mem[index][15:8]  <= wdata[15:8];
      if (be[2]) mem[index][23:16] <= wdata[23:16];
      if (be[3]) mem[index][31:24] <= wdata[31:24];
    end
  end

endmodule
