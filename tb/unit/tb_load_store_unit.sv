// Load/store unit test: every load and store type at every aligned byte
// offset, with fixed and random data. The expected values are worked out
// byte by byte, the way memory sees them.

module tb_load_store_unit;

  logic [2:0]  funct3;
  logic [1:0]  byte_offset;
  logic [31:0] store_data, wdata, rdata, load_data;
  logic [3:0]  byte_en;
  int          errors = 0;
  int          checks = 0;

  load_store_unit dut (
    .funct3      (funct3),
    .byte_offset (byte_offset),
    .store_data  (store_data),
    .wdata       (wdata),
    .byte_en     (byte_en),
    .rdata       (rdata),
    .load_data   (load_data)
  );

  // Store check: write into a word full of 0xEE using the byte enables
  // and compare with what the store should leave in memory.
  task check_store(input logic [2:0] f3, input logic [1:0] off, input logic [31:0] data);
    logic [7:0]  mem_got [4];
    logic [7:0]  mem_exp [4];
    int          size;
    funct3      = f3;
    byte_offset = off;
    store_data  = data;
    #1;
    size = (f3[1:0] == 2'b00) ? 1 : (f3[1:0] == 2'b01) ? 2 : 4;
    for (int i = 0; i < 4; i++) begin
      mem_got[i] = byte_en[i] ? wdata[8*i +: 8] : 8'hEE;
      mem_exp[i] = 8'hEE;
    end
    for (int i = 0; i < size; i++)
      mem_exp[off + i] = data[8*i +: 8];
    checks++;
    if ({mem_got[3], mem_got[2], mem_got[1], mem_got[0]} !== {mem_exp[3], mem_exp[2], mem_exp[1], mem_exp[0]}) begin
      $display("  store f3=%b off=%0d data=%08h: memory %02h%02h%02h%02h, expected %02h%02h%02h%02h",
               f3, off, data, mem_got[3], mem_got[2], mem_got[1], mem_got[0],
               mem_exp[3], mem_exp[2], mem_exp[1], mem_exp[0]);
      errors++;
    end
  endtask

  task check_load(input logic [2:0] f3, input logic [1:0] off, input logic [31:0] word);
    logic [31:0] expected;
    logic [7:0]  b;
    logic [15:0] h;
    funct3      = f3;
    byte_offset = off;
    rdata       = word;
    #1;
    b = word[8*off +: 8];
    h = word[8*off +: 16];
    case (f3)
      3'b000:  expected = {{24{b[7]}}, b};
      3'b001:  expected = {{16{h[15]}}, h};
      3'b100:  expected = {24'd0, b};
      3'b101:  expected = {16'd0, h};
      default: expected = word;
    endcase
    checks++;
    if (load_data !== expected) begin
      $display("  load f3=%b off=%0d word=%08h -> %08h, expected %08h",
               f3, off, word, load_data, expected);
      errors++;
    end
  endtask

  logic [31:0] patterns [4];

  initial begin
    patterns[0] = 32'h8899AABB;
    patterns[1] = 32'h12345678;
    patterns[2] = 32'hFFFFFFFF;
    patterns[3] = 32'h00000000;

    foreach (patterns[p]) begin
      for (int off = 0; off < 4; off++) begin
        check_store(3'b000, off[1:0], patterns[p]);                 // sb
        check_load (3'b000, off[1:0], patterns[p]);                 // lb
        check_load (3'b100, off[1:0], patterns[p]);                 // lbu
      end
      for (int off = 0; off < 4; off += 2) begin
        check_store(3'b001, off[1:0], patterns[p]);                 // sh
        check_load (3'b001, off[1:0], patterns[p]);                 // lh
        check_load (3'b101, off[1:0], patterns[p]);                 // lhu
      end
      check_store(3'b010, 2'd0, patterns[p]);                       // sw
      check_load (3'b010, 2'd0, patterns[p]);                       // lw
    end

    // a few written out by hand
    check_load(3'b000, 2'd3, 32'h80000000);   // lb of 0x80 -> 0xFFFFFF80
    check_load(3'b101, 2'd2, 32'h80000000);   // lhu of 0x8000 -> 0x00008000

    for (int i = 0; i < 1000; i++) begin
      logic [31:0] d;
      logic [1:0]  off;
      d   = $urandom;
      off = $urandom;
      check_store(3'b000, off, d);
      check_load (3'b000, off, d);
      check_load (3'b100, off, d);
      check_store(3'b001, {off[1], 1'b0}, d);
      check_load (3'b001, {off[1], 1'b0}, d);
      check_load (3'b101, {off[1], 1'b0}, d);
      check_store(3'b010, 2'd0, d);
      check_load (3'b010, 2'd0, d);
    end

    if (errors == 0)
      $display("PASS  tb_load_store_unit (%0d checks)", checks);
    else
      $display("FAIL  tb_load_store_unit (%0d errors)", errors);
    $finish;
  end

endmodule
