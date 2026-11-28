// Branch comparator unit test: all six branch types with signed/unsigned
// edge values, then random values. funct3 010 and 011 are not branches
// and must never say taken.

module tb_branch_unit;

  logic [31:0] a;
  logic [31:0] b;
  logic [2:0]  funct3;
  logic        taken;
  int          errors = 0;
  int          checks = 0;

  logic [31:0] edges [8];

  branch_unit dut (
    .a      (a),
    .b      (b),
    .funct3 (funct3),
    .taken  (taken)
  );

  function automatic logic model(input logic [2:0] f, input logic [31:0] x, input logic [31:0] y);
    case (f)
      3'b000:  return x == y;
      3'b001:  return x != y;
      3'b100:  return $signed(x) <  $signed(y);
      3'b101:  return $signed(x) >= $signed(y);
      3'b110:  return x <  y;
      3'b111:  return x >= y;
      default: return 1'b0;
    endcase
  endfunction

  task check(input logic [2:0] f, input logic [31:0] x, input logic [31:0] y, input logic expected);
    funct3 = f;
    a      = x;
    b      = y;
    #1;
    checks++;
    if (taken !== expected) begin
      $display("  funct3=%b a=%08h b=%08h -> %b, expected %b", f, x, y, taken, expected);
      errors++;
    end
  endtask

  initial begin
    edges[0] = 32'h0;        edges[1] = 32'h1;        edges[2] = 32'hFFFFFFFF; edges[3] = 32'h7FFFFFFF;
    edges[4] = 32'h80000000; edges[5] = 32'h80000001; edges[6] = 32'd100;      edges[7] = 32'hFFFFFF9C;

    // a few written out by hand
    check(3'b000, 32'd5, 32'd5, 1'b1);                  // beq equal
    check(3'b001, 32'd5, 32'd5, 1'b0);                  // bne equal
    check(3'b100, 32'hFFFFFFFF, 32'd0, 1'b1);           // blt  -1 < 0
    check(3'b110, 32'hFFFFFFFF, 32'd0, 1'b0);           // bltu big number is not < 0
    check(3'b101, 32'h80000000, 32'h7FFFFFFF, 1'b0);    // bge  min >= max is false
    check(3'b111, 32'h80000000, 32'h7FFFFFFF, 1'b1);    // bgeu
    check(3'b101, 32'd7, 32'd7, 1'b1);                  // bge equal
    check(3'b111, 32'd7, 32'd7, 1'b1);                  // bgeu equal

    // every pair of edge values, every funct3 (including the two non-branches)
    for (int f = 0; f < 8; f++)
      foreach (edges[i])
        foreach (edges[j])
          check(f[2:0], edges[i], edges[j], model(f[2:0], edges[i], edges[j]));

    // random
    for (int i = 0; i < 3000; i++) begin
      logic [31:0] x, y;
      logic [2:0]  f;
      x = $urandom;
      y = (i % 3 == 0) ? x : $urandom;   // equal values often
      f = $urandom;
      check(f, x, y, model(f, x, y));
    end

    if (errors == 0)
      $display("PASS  tb_branch_unit (%0d checks)", checks);
    else
      $display("FAIL  tb_branch_unit (%0d errors)", errors);
    $finish;
  end

endmodule
