// Forwarding unit test: the cases from the book written out one by one,
// then random register numbers (from a small range so they often match)
// checked against a reference model.

module tb_forwarding_unit;

  import riscv_pkg::*;

  logic [4:0] ex_rs1, ex_rs2, id_rs1, id_rs2, mem_rd, wb_rd;
  logic       mem_reg_write, wb_reg_write;
  logic [1:0] forward_a, forward_b;
  logic       forward_id_a, forward_id_b;
  int         errors = 0;
  int         checks = 0;

  forwarding_unit dut (
    .ex_rs1        (ex_rs1),
    .ex_rs2        (ex_rs2),
    .id_rs1        (id_rs1),
    .id_rs2        (id_rs2),
    .mem_reg_write (mem_reg_write),
    .mem_rd        (mem_rd),
    .wb_reg_write  (wb_reg_write),
    .wb_rd         (wb_rd),
    .forward_a     (forward_a),
    .forward_b     (forward_b),
    .forward_id_a  (forward_id_a),
    .forward_id_b  (forward_id_b)
  );

  function automatic logic [1:0] model_ex(input logic [4:0] rs);
    if (mem_reg_write && mem_rd != 0 && mem_rd == rs) return FWD_MEM;
    if (wb_reg_write  && wb_rd  != 0 && wb_rd  == rs) return FWD_WB;
    return FWD_NONE;
  endfunction

  task set(input logic [4:0] e1, input logic [4:0] e2, input logic [4:0] i1, input logic [4:0] i2,
           input logic mw, input logic [4:0] md, input logic ww, input logic [4:0] wd);
    ex_rs1 = e1; ex_rs2 = e2; id_rs1 = i1; id_rs2 = i2;
    mem_reg_write = mw; mem_rd = md; wb_reg_write = ww; wb_rd = wd;
    #1;
  endtask

  task expect_fwd(input string name, input logic [1:0] fa, input logic [1:0] fb,
                  input logic fia, input logic fib);
    checks++;
    if ({forward_a, forward_b, forward_id_a, forward_id_b} !== {fa, fb, fia, fib}) begin
      $display("  %-28s got A=%b B=%b idA=%b idB=%b, expected A=%b B=%b idA=%b idB=%b",
               name, forward_a, forward_b, forward_id_a, forward_id_b, fa, fb, fia, fib);
      errors++;
    end
  endtask

  initial begin
    //   ex_rs1 ex_rs2 id_rs1 id_rs2  mem_rw mem_rd  wb_rw wb_rd
    set(1, 2, 3, 4,  0, 0,  0, 0);
    expect_fwd("no writers",            FWD_NONE, FWD_NONE, 0, 0);
    set(1, 2, 3, 4,  1, 5,  1, 6);
    expect_fwd("no match",              FWD_NONE, FWD_NONE, 0, 0);
    set(1, 2, 3, 4,  1, 1,  0, 0);
    expect_fwd("EX/MEM -> rs1",         FWD_MEM,  FWD_NONE, 0, 0);
    set(1, 2, 3, 4,  1, 2,  0, 0);
    expect_fwd("EX/MEM -> rs2",         FWD_NONE, FWD_MEM,  0, 0);
    set(1, 2, 3, 4,  0, 0,  1, 1);
    expect_fwd("MEM/WB -> rs1",         FWD_WB,   FWD_NONE, 0, 0);
    set(1, 2, 3, 4,  0, 0,  1, 2);
    expect_fwd("MEM/WB -> rs2",         FWD_NONE, FWD_WB,   0, 0);
    set(1, 1, 3, 4,  1, 1,  0, 0);
    expect_fwd("EX/MEM -> both",        FWD_MEM,  FWD_MEM,  0, 0);
    set(1, 2, 3, 4,  1, 1,  1, 1);
    expect_fwd("both match, EX/MEM wins", FWD_MEM, FWD_NONE, 0, 0);
    set(1, 2, 3, 4,  1, 2,  1, 1);
    expect_fwd("A from WB, B from MEM", FWD_WB,   FWD_MEM,  0, 0);
    set(0, 0, 0, 0,  1, 0,  1, 0);
    expect_fwd("rd = x0 never forwarded", FWD_NONE, FWD_NONE, 0, 0);
    set(1, 2, 3, 4,  0, 1,  0, 2);
    expect_fwd("RegWrite = 0",          FWD_NONE, FWD_NONE, 0, 0);
    set(1, 2, 3, 4,  1, 3,  0, 0);
    expect_fwd("EX/MEM -> ID rs1",      FWD_NONE, FWD_NONE, 1, 0);
    set(1, 2, 3, 4,  1, 4,  0, 0);
    expect_fwd("EX/MEM -> ID rs2",      FWD_NONE, FWD_NONE, 0, 1);
    set(1, 2, 3, 4,  0, 0,  1, 3);
    expect_fwd("MEM/WB not to ID",      FWD_NONE, FWD_NONE, 0, 0);

    // random
    for (int i = 0; i < 5000; i++) begin
      set($urandom_range(0, 3), $urandom_range(0, 3), $urandom_range(0, 3), $urandom_range(0, 3),
          $urandom, $urandom_range(0, 3), $urandom, $urandom_range(0, 3));
      expect_fwd("random", model_ex(ex_rs1), model_ex(ex_rs2),
                 mem_reg_write && mem_rd != 0 && mem_rd == id_rs1,
                 mem_reg_write && mem_rd != 0 && mem_rd == id_rs2);
    end

    if (errors == 0)
      $display("PASS  tb_forwarding_unit (%0d checks)", checks);
    else
      $display("FAIL  tb_forwarding_unit (%0d errors)", errors);
    $finish;
  end

endmodule
