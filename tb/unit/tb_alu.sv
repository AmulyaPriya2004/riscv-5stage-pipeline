// ALU unit test: directed corner cases, then random operands for every
// operation, checked against a simple reference model.

module tb_alu;

  import riscv_pkg::*;

  logic [31:0] a;
  logic [31:0] b;
  logic [3:0]  op;
  logic [31:0] result;
  int          errors = 0;
  int          checks = 0;

  logic [3:0] ops [10];

  initial begin
    ops[0] = ALU_ADD;  ops[1] = ALU_SUB;  ops[2] = ALU_SLL;  ops[3] = ALU_SLT;
    ops[4] = ALU_SLTU; ops[5] = ALU_XOR;  ops[6] = ALU_SRL;  ops[7] = ALU_SRA;
    ops[8] = ALU_OR;   ops[9] = ALU_AND;
  end

  alu dut (
    .a      (a),
    .b      (b),
    .alu_op (op),
    .result (result)
  );

  function automatic logic [31:0] model(input logic [3:0] f, input logic [31:0] x, input logic [31:0] y);
    case (f)
      ALU_ADD:  return x + y;
      ALU_SUB:  return x - y;
      ALU_SLL:  return x << y[4:0];
      ALU_SLT:  return {31'd0, $signed(x) < $signed(y)};
      ALU_SLTU: return {31'd0, x < y};
      ALU_XOR:  return x ^ y;
      ALU_SRL:  return x >> y[4:0];
      ALU_SRA:  return $unsigned($signed(x) >>> y[4:0]);
      ALU_OR:   return x | y;
      ALU_AND:  return x & y;
      default:  return 32'd0;
    endcase
  endfunction

  task check(input logic [3:0] t_op, input logic [31:0] t_a,
             input logic [31:0] t_b, input logic [31:0] expected);
    op = t_op;
    a  = t_a;
    b  = t_b;
    #1;
    checks++;
    if (result !== expected) begin
      $display("  op=%b a=%08h b=%08h -> %08h, expected %08h", op, a, b, result, expected);
      errors++;
    end
  endtask

  initial begin
    #1;
    // ---- directed ----
    check(ALU_ADD,  32'd5,        32'd7,        32'd12);
    check(ALU_ADD,  32'hFFFFFFFF, 32'd1,        32'd0);         // wraps around
    check(ALU_ADD,  32'h7FFFFFFF, 32'd1,        32'h80000000);  // signed overflow
    check(ALU_SUB,  32'd5,        32'd7,        32'hFFFFFFFE);
    check(ALU_SUB,  32'h80000000, 32'd1,        32'h7FFFFFFF);
    check(ALU_SUB,  32'd0,        32'd0,        32'd0);

    check(ALU_AND,  32'hF0F0F0F0, 32'hFF00FF00, 32'hF000F000);
    check(ALU_OR,   32'hF0F0F0F0, 32'h0F000F00, 32'hFFF0FFF0);
    check(ALU_XOR,  32'hFFFF0000, 32'hFF00FF00, 32'h00FFFF00);

    check(ALU_SLL,  32'h00000001, 32'd0,        32'h00000001);
    check(ALU_SLL,  32'h00000001, 32'd31,       32'h80000000);
    check(ALU_SLL,  32'h00000001, 32'd33,       32'h00000002);  // only b[4:0] is used
    check(ALU_SRL,  32'h80000000, 32'd31,       32'h00000001);
    check(ALU_SRL,  32'h80000000, 32'd0,        32'h80000000);
    check(ALU_SRA,  32'h80000000, 32'd31,       32'hFFFFFFFF);
    check(ALU_SRA,  32'h40000000, 32'd30,       32'h00000001);
    check(ALU_SRA,  32'h80000000, 32'hFFFFFFE4, 32'hF8000000);  // shift by 4

    check(ALU_SLT,  32'hFFFFFFFF, 32'd1,        32'd1);         // -1 < 1
    check(ALU_SLT,  32'd1,        32'hFFFFFFFF, 32'd0);
    check(ALU_SLT,  32'd3,        32'd3,        32'd0);
    check(ALU_SLT,  32'h80000000, 32'h7FFFFFFF, 32'd1);         // most negative < most positive
    check(ALU_SLTU, 32'hFFFFFFFF, 32'd1,        32'd0);
    check(ALU_SLTU, 32'd1,        32'hFFFFFFFF, 32'd1);
    check(ALU_SLTU, 32'd0,        32'd0,        32'd0);

    // ---- random ----
    for (int i = 0; i < 2000; i++) begin
      logic [31:0] x, y;
      x = $urandom;
      y = $urandom;
      if (i % 4 == 0) y = $urandom_range(0, 40);   // small values for shifts
      foreach (ops[k])
        check(ops[k], x, y, model(ops[k], x, y));
    end

    if (errors == 0)
      $display("PASS  tb_alu (%0d checks)", checks);
    else
      $display("FAIL  tb_alu (%0d errors)", errors);
    $finish;
  end

endmodule
