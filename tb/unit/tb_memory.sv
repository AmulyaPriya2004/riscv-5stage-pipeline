// Memory model tests: request/ready timing for 0, 3 and 256 wait states,
// read data (and garbage outside the ready cycle), byte-enable writes, and
// that a write only happens in the ready cycle.

module tb_memory;

  logic clk = 1'b0;
  logic rst = 1'b1;
  int   errors = 0;
  int   checks = 0;

  always #5 clk = ~clk;

  // instruction memory, no wait states
  logic        i0_req = 0;
  logic [31:0] i0_addr = 0, i0_rdata;
  logic        i0_ready;

  instr_mem #(.DEPTH(1024), .WAIT_STATES(0)) u_imem0 (
    .clk(clk), .rst(rst), .req(i0_req), .addr(i0_addr), .rdata(i0_rdata), .ready(i0_ready)
  );

  // instruction memory, 3 wait states
  logic        i3_req = 0;
  logic [31:0] i3_addr = 0, i3_rdata;
  logic        i3_ready;

  instr_mem #(.DEPTH(1024), .WAIT_STATES(3)) u_imem3 (
    .clk(clk), .rst(rst), .req(i3_req), .addr(i3_addr), .rdata(i3_rdata), .ready(i3_ready)
  );

  // instruction memory, 256 wait states (more than 8 bits, used to wrap to 0)
  logic        i256_req = 0;
  logic [31:0] i256_rdata;
  logic        i256_ready;

  instr_mem #(.DEPTH(1024), .WAIT_STATES(256)) u_imem256 (
    .clk(clk), .rst(rst), .req(i256_req), .addr(32'h0000_0010), .rdata(i256_rdata), .ready(i256_ready)
  );

  // data memory, 2 wait states
  logic        d_req = 0, d_we = 0;
  logic [3:0]  d_be = 0;
  logic [31:0] d_addr = 0, d_wdata = 0, d_rdata;
  logic        d_ready;

  data_mem #(.DEPTH(1024), .WAIT_STATES(2)) u_dmem (
    .clk(clk), .rst(rst), .req(d_req), .we(d_we), .be(d_be), .addr(d_addr),
    .wdata(d_wdata), .rdata(d_rdata), .ready(d_ready)
  );

  task expect_eq(input string name, input logic [31:0] got, input logic [31:0] expected);
    checks++;
    if (got !== expected) begin
      $display("  %s: got %08h, expected %08h", name, got, expected);
      errors++;
    end
  endtask

  // Count how many cycles after raising req the memory says ready.
  // Inputs change on the falling edge, ready is sampled just before the rising edge.
  task data_access(input logic we, input logic [3:0] be, input logic [31:0] addr,
                   input logic [31:0] wdata, output int waited, output logic [31:0] rdata);
    @(negedge clk);
    d_req = 1; d_we = we; d_be = be; d_addr = addr; d_wdata = wdata;
    waited = 0;
    #1;
    while (!d_ready) begin
      @(negedge clk);
      #1;
      waited++;
    end
    rdata = d_rdata;
    @(negedge clk);
    d_req = 0; d_we = 0;
  endtask

  initial begin
    int          waited;
    logic [31:0] rd;

    for (int i = 0; i < 1024; i++) begin
      u_imem0.mem[i] = 32'h1000_0000 + i;
      u_imem3.mem[i] = 32'h3000_0000 + i;
      u_imem256.mem[i] = 32'h2560_0000 + i;
      u_dmem.mem[i]  = 32'h0;
    end

    @(negedge clk);
    rst = 0;

    // ---- instruction memory, 0 wait states ----
    @(negedge clk);
    i0_req = 0;
    #1;
    expect_eq("imem0 ready without req", i0_ready, 0);
    i0_req = 1; i0_addr = 32'h0000_0010;
    #1;
    expect_eq("imem0 ready same cycle", i0_ready, 1);
    expect_eq("imem0 rdata", i0_rdata, 32'h1000_0004);
    @(negedge clk);
    i0_addr = 32'h0000_0FFC;
    #1;
    expect_eq("imem0 back to back ready", i0_ready, 1);
    expect_eq("imem0 last word", i0_rdata, 32'h1000_03FF);
    i0_req = 0;

    // ---- instruction memory, 3 wait states ----
    @(negedge clk);
    i3_req = 1; i3_addr = 32'h0000_0008;
    for (int c = 0; c < 3; c++) begin
      #1;
      expect_eq($sformatf("imem3 wait cycle %0d", c), i3_ready, 0);
      @(negedge clk);
    end
    #1;
    expect_eq("imem3 ready after 3 waits", i3_ready, 1);
    expect_eq("imem3 rdata", i3_rdata, 32'h3000_0002);
    // keep req high: the next request has to wait again
    @(negedge clk);
    i3_addr = 32'h0000_000C;
    #1;
    expect_eq("imem3 second request waits", i3_ready, 0);
    // drop req in the middle: counter restarts
    @(negedge clk);
    i3_req = 0;
    @(negedge clk);
    i3_req = 1;
    #1;
    expect_eq("imem3 restart after req dropped", i3_ready, 0);
    repeat (3) @(negedge clk);
    #1;
    expect_eq("imem3 ready after restart", i3_ready, 1);
    expect_eq("imem3 rdata 2", i3_rdata, 32'h3000_0003);
    @(negedge clk);
    i3_req = 0;

    // ---- rdata is only valid in the ready cycle ----
    @(negedge clk);
    i3_req = 1; i3_addr = 32'h0000_0008;
    #1;
    expect_eq("imem3 rdata garbage while waiting", i3_rdata, 32'hBADBAD00);
    repeat (3) @(negedge clk);
    #1;
    expect_eq("imem3 rdata valid when ready", i3_rdata, 32'h3000_0002);
    @(negedge clk);
    i3_req = 0;

    // ---- instruction memory, 256 wait states ----
    @(negedge clk);
    i256_req = 1;
    repeat (255) @(negedge clk);
    #1;
    expect_eq("imem256 not ready after 255 cycles", i256_ready, 0);
    @(negedge clk);
    #1;
    expect_eq("imem256 ready after 256 cycles", i256_ready, 1);
    @(negedge clk);
    i256_req = 0;

    // ---- data memory, 2 wait states ----
    data_access(1, 4'b1111, 32'h0000_0100, 32'h11223344, waited, rd);
    expect_eq("dmem write waited 2", waited, 2);
    data_access(0, 4'b0000, 32'h0000_0100, 32'h0, waited, rd);
    expect_eq("dmem read waited 2", waited, 2);
    expect_eq("dmem read back", rd, 32'h11223344);

    // byte enables
    data_access(1, 4'b0001, 32'h0000_0100, 32'hAAAAAAAA, waited, rd);
    data_access(1, 4'b0100, 32'h0000_0100, 32'hBBBBBBBB, waited, rd);
    data_access(0, 4'b0000, 32'h0000_0100, 32'h0, waited, rd);
    expect_eq("dmem byte enables", rd, 32'h11BB33AA);
    data_access(1, 4'b1100, 32'h0000_0100, 32'hCCCC0000, waited, rd);
    data_access(0, 4'b0000, 32'h0000_0100, 32'h0, waited, rd);
    expect_eq("dmem upper half", rd, 32'hCCCC33AA);

    // a write is not done before ready
    @(negedge clk);
    d_req = 1; d_we = 1; d_be = 4'b1111; d_addr = 32'h0000_0200; d_wdata = 32'h55555555;
    @(negedge clk);
    expect_eq("dmem no write before ready", u_dmem.mem[128], 32'h0);
    @(negedge clk);
    @(negedge clk);
    expect_eq("dmem written after ready", u_dmem.mem[128], 32'h55555555);
    d_req = 0; d_we = 0;

    // write with req low does nothing
    @(negedge clk);
    d_req = 0; d_we = 1; d_be = 4'b1111; d_addr = 32'h0000_0204; d_wdata = 32'h66666666;
    repeat (4) @(negedge clk);
    expect_eq("dmem no write without req", u_dmem.mem[129], 32'h0);
    d_we = 0;

    if (errors == 0)
      $display("PASS  tb_memory (%0d checks)", checks);
    else
      $display("FAIL  tb_memory (%0d errors)", errors);
    $finish;
  end

endmodule
