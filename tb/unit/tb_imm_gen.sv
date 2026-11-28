// Immediate generator unit test.
// The testbench encodes real instructions with a known immediate (the
// encoder functions below follow the RISC-V spec bit layout), then checks
// that imm_gen gets the same immediate back. Edge values and random ones.

module tb_imm_gen;

  import riscv_pkg::*;

  logic [31:0] instr;
  logic [31:0] imm;
  int          errors = 0;
  int          checks = 0;

  imm_gen dut (
    .instr (instr),
    .imm   (imm)
  );

  // ---- encoders (random registers / funct fields around the immediate) ----
  function automatic logic [31:0] enc_i(input logic [6:0] op, input logic [11:0] im);
    logic [4:0] rs1, rd;
    logic [2:0] f3;
    rs1 = $urandom; rd = $urandom; f3 = $urandom;
    return {im, rs1, f3, rd, op};
  endfunction

  function automatic logic [31:0] enc_s(input logic [11:0] im);
    logic [4:0] rs1, rs2;
    logic [2:0] f3;
    rs1 = $urandom; rs2 = $urandom; f3 = $urandom;
    return {im[11:5], rs2, rs1, f3, im[4:0], OP_STORE};
  endfunction

  function automatic logic [31:0] enc_b(input logic [12:0] im);
    logic [4:0] rs1, rs2;
    logic [2:0] f3;
    rs1 = $urandom; rs2 = $urandom; f3 = $urandom;
    return {im[12], im[10:5], rs2, rs1, f3, im[4:1], im[11], OP_BRANCH};
  endfunction

  function automatic logic [31:0] enc_u(input logic [6:0] op, input logic [19:0] im);
    logic [4:0] rd;
    rd = $urandom;
    return {im, rd, op};
  endfunction

  function automatic logic [31:0] enc_j(input logic [20:0] im);
    logic [4:0] rd;
    rd = $urandom;
    return {im[20], im[10:1], im[11], im[19:12], rd, OP_JAL};
  endfunction

  task check(input string name, input logic [31:0] ins, input logic [31:0] expected);
    instr = ins;
    #1;
    checks++;
    if (imm !== expected) begin
      $display("  %-6s instr=%08h -> imm %08h, expected %08h", name, instr, imm, expected);
      errors++;
    end
  endtask

  task check_all(input logic [31:0] v);
    logic [11:0] i12;
    logic [12:0] b13;
    logic [19:0] u20;
    logic [20:0] j21;
    i12 = v[11:0];
    b13 = {v[12:1], 1'b0};
    u20 = v[19:0];
    j21 = {v[20:1], 1'b0};
    check("addi",  enc_i(OP_IMM,  i12), {{20{i12[11]}}, i12});
    check("load",  enc_i(OP_LOAD, i12), {{20{i12[11]}}, i12});
    check("jalr",  enc_i(OP_JALR, i12), {{20{i12[11]}}, i12});
    check("store", enc_s(i12),          {{20{i12[11]}}, i12});
    check("branch",enc_b(b13),          {{19{b13[12]}}, b13});
    check("lui",   enc_u(OP_LUI,   u20), {u20, 12'd0});
    check("auipc", enc_u(OP_AUIPC, u20), {u20, 12'd0});
    check("jal",   enc_j(j21),          {{11{j21[20]}}, j21});
  endtask

  initial begin
    // edge values: 0, -1, smallest and largest of each field
    check_all(32'h0000_0000);
    check_all(32'hFFFF_FFFF);
    check_all(32'h0000_07FF);   // largest positive 12-bit
    check_all(32'h0000_0800);   // smallest negative 12-bit
    check_all(32'h0000_0FFE);
    check_all(32'h0000_1000);
    check_all(32'h000F_FFFF);
    check_all(32'h0008_0000);
    check_all(32'h0010_0000);
    check_all(32'h0000_0002);

    // a few real instructions taken from the assembler
    check("addi",  32'hFFF00093, 32'hFFFFFFFF);   // addi x1, x0, -1
    check("sw",    32'hFE112E23, 32'hFFFFFFFC);   // sw x1, -4(x2)
    check("beq",   32'hFE000EE3, 32'hFFFFFFFC);   // beq x0, x0, -4
    check("jal",   32'h008000EF, 32'h00000008);   // jal x1, +8
    check("lui",   32'h123450B7, 32'h12345000);   // lui x1, 0x12345

    // random
    for (int i = 0; i < 1000; i++)
      check_all($urandom);

    // opcodes without an immediate give 0
    check("R-type", 32'h002081B3, 32'd0);         // add x3, x1, x2

    if (errors == 0)
      $display("PASS  tb_imm_gen (%0d checks)", checks);
    else
      $display("FAIL  tb_imm_gen (%0d errors)", errors);
    $finish;
  end

endmodule
