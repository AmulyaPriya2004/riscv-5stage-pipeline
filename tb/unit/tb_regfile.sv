// Register file test: reset, every register through both read ports,
// x0, write enable, and the same-cycle write-to-read bypass.

module tb_regfile;

  logic        clk = 1'b0;
  logic        rst = 1'b1;
  logic [4:0]  rs1_addr = 5'd0;
  logic [4:0]  rs2_addr = 5'd0;
  logic [31:0] rs1_data;
  logic [31:0] rs2_data;
  logic        we = 1'b0;
  logic [4:0]  rd_addr = 5'd0;
  logic [31:0] rd_data = 32'd0;
  int          errors = 0;
  int          checks = 0;

  logic [31:0] values [32];

  always #5 clk = ~clk;

  regfile dut (
    .clk      (clk),
    .rst      (rst),
    .rs1_addr (rs1_addr),
    .rs2_addr (rs2_addr),
    .rs1_data (rs1_data),
    .rs2_data (rs2_data),
    .we       (we),
    .rd_addr  (rd_addr),
    .rd_data  (rd_data)
  );

  task write_reg(input logic [4:0] addr, input logic [31:0] data);
    @(negedge clk);
    we      = 1'b1;
    rd_addr = addr;
    rd_data = data;
    @(negedge clk);
    we      = 1'b0;
  endtask

  task expect_eq(input string name, input logic [31:0] got, input logic [31:0] expected);
    checks++;
    if (got !== expected) begin
      $display("  %s: got %08h, expected %08h", name, got, expected);
      errors++;
    end
  endtask

  initial begin
    @(negedge clk);
    rst = 1'b0;

    // after reset every register is 0
    for (int r = 0; r < 32; r++) begin
      rs1_addr = r[4:0];
      #1;
      expect_eq($sformatf("x%0d after reset", r), rs1_data, 32'd0);
    end

    // write all registers, then read them all back through both ports
    for (int r = 0; r < 32; r++) begin
      values[r] = (r == 0) ? 32'd0 : $urandom;
      write_reg(r[4:0], (r == 0) ? 32'hFFFFFFFF : values[r]);   // x0 write must be ignored
    end
    for (int r = 0; r < 32; r++) begin
      rs1_addr = r[4:0];
      rs2_addr = 5'(31 - r);
      #1;
      expect_eq($sformatf("rs1 x%0d", r), rs1_data, values[r]);
      expect_eq($sformatf("rs2 x%0d", 31 - r), rs2_data, values[31 - r]);
    end

    // we = 0 must not write
    @(negedge clk);
    we = 1'b0; rd_addr = 5'd9; rd_data = 32'h0BADF00D;
    @(negedge clk);
    rs1_addr = 5'd9;
    #1;
    expect_eq("we=0 keeps x9", rs1_data, values[9]);

    // bypass: read the register in the same cycle it is written
    @(negedge clk);
    we       = 1'b1;
    rd_addr  = 5'd7;
    rd_data  = 32'hCAFEF00D;
    rs1_addr = 5'd7;
    rs2_addr = 5'd7;
    #1;
    expect_eq("bypass rs1", rs1_data, 32'hCAFEF00D);
    expect_eq("bypass rs2", rs2_data, 32'hCAFEF00D);
    rs2_addr = 5'd8;
    #1;
    expect_eq("no bypass for other register", rs2_data, values[8]);
    @(negedge clk);
    we = 1'b0;
    #1;
    expect_eq("x7 after write", rs1_data, 32'hCAFEF00D);

    // writing x0 with the bypass active still reads 0
    @(negedge clk);
    we = 1'b1; rd_addr = 5'd0; rd_data = 32'h12345678; rs1_addr = 5'd0;
    #1;
    expect_eq("x0 bypass", rs1_data, 32'd0);
    @(negedge clk);
    we = 1'b0;

    // reset clears again
    rst = 1'b1;
    @(negedge clk);
    rst = 1'b0;
    rs1_addr = 5'd7;
    #1;
    expect_eq("x7 after second reset", rs1_data, 32'd0);

    if (errors == 0)
      $display("PASS  tb_regfile (%0d checks)", checks);
    else
      $display("FAIL  tb_regfile (%0d errors)", errors);
    $finish;
  end

endmodule
