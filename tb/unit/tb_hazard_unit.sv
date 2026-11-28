// Hazard detection unit test.
// First every case from the README written out by hand (including the
// priority between memory stall, data stall and branch flush), then random
// inputs checked against a reference model.

module tb_hazard_unit;

  logic [4:0] id_rs1, id_rs2, ex_rd, mem_rd;
  logic       id_branch, id_jalr, id_take;
  logic       ex_reg_write, ex_mem_read, mem_mem_read;
  logic       imem_req, imem_ready, dmem_req, dmem_ready;
  logic       pc_write, if_id_write, if_flush, id_ex_bubble, pipe_write;
  int         errors = 0;
  int         checks = 0;

  hazard_unit dut (
    .id_rs1       (id_rs1),
    .id_rs2       (id_rs2),
    .id_branch    (id_branch),
    .id_jalr      (id_jalr),
    .id_take      (id_take),
    .ex_rd        (ex_rd),
    .ex_reg_write (ex_reg_write),
    .ex_mem_read  (ex_mem_read),
    .mem_rd       (mem_rd),
    .mem_mem_read (mem_mem_read),
    .imem_req     (imem_req),
    .imem_ready   (imem_ready),
    .dmem_req     (dmem_req),
    .dmem_ready   (dmem_ready),
    .pc_write     (pc_write),
    .if_id_write  (if_id_write),
    .if_flush     (if_flush),
    .id_ex_bubble (id_ex_bubble),
    .pipe_write   (pipe_write)
  );

  // outputs packed as {pc_write, if_id_write, if_flush, id_ex_bubble, pipe_write}
  localparam logic [4:0] NORMAL = 5'b11001;
  localparam logic [4:0] STALL  = 5'b00011;
  localparam logic [4:0] FLUSH  = 5'b11101;
  localparam logic [4:0] FREEZE = 5'b00000;

  // put every input in a quiet state: nothing in flight, memories ready
  task clear();
    id_rs1 = 5'd1;  id_rs2 = 5'd2;
    id_branch = 0;  id_jalr = 0;  id_take = 0;
    ex_rd = 5'd0;   ex_reg_write = 0; ex_mem_read = 0;
    mem_rd = 5'd0;  mem_mem_read = 0;
    imem_req = 1;   imem_ready = 1;
    dmem_req = 0;   dmem_ready = 0;
  endtask

  task expect_out(input string name, input logic [4:0] expected);
    logic [4:0] got;
    #1;
    got = {pc_write, if_id_write, if_flush, id_ex_bubble, pipe_write};
    checks++;
    if (got !== expected) begin
      $display("  %-44s got %b, expected %b", name, got, expected);
      errors++;
    end
  endtask

  function automatic logic [4:0] model();
    logic mem_stall, load_use, wait_ex, wait_mem;
    logic u1, u2;
    mem_stall = (imem_req && !imem_ready) || (dmem_req && !dmem_ready);
    load_use  = ex_mem_read && ex_rd != 0 && (ex_rd == id_rs1 || ex_rd == id_rs2);
    u1 = id_branch || id_jalr;
    u2 = id_branch;
    wait_ex  = ex_reg_write && ex_rd != 0 && ((u1 && ex_rd == id_rs1) || (u2 && ex_rd == id_rs2));
    wait_mem = mem_mem_read && mem_rd != 0 && ((u1 && mem_rd == id_rs1) || (u2 && mem_rd == id_rs2));
    if (mem_stall)                       return FREEZE;
    if (load_use || wait_ex || wait_mem) return STALL;
    if (id_take)                         return FLUSH;
    return NORMAL;
  endfunction

  initial begin
    clear();
    expect_out("nothing going on", NORMAL);

    // ---- load-use ----
    clear(); ex_mem_read = 1; ex_reg_write = 1; ex_rd = 1;
    expect_out("load-use on rs1", STALL);
    clear(); ex_mem_read = 1; ex_reg_write = 1; ex_rd = 2;
    expect_out("load-use on rs2", STALL);
    clear(); ex_mem_read = 1; ex_reg_write = 1; ex_rd = 7;
    expect_out("load, no dependency", NORMAL);
    clear(); ex_mem_read = 1; ex_reg_write = 1; ex_rd = 0; id_rs1 = 0;
    expect_out("load into x0", NORMAL);
    clear(); ex_reg_write = 1; ex_rd = 1;
    expect_out("ALU in EX, normal instr in ID (forward)", NORMAL);

    // ---- branch operand not ready ----
    clear(); id_branch = 1; ex_reg_write = 1; ex_rd = 1;
    expect_out("branch needs ALU result in EX (rs1)", STALL);
    clear(); id_branch = 1; ex_reg_write = 1; ex_rd = 2;
    expect_out("branch needs ALU result in EX (rs2)", STALL);
    clear(); id_jalr = 1; ex_reg_write = 1; ex_rd = 1;
    expect_out("jalr needs ALU result in EX", STALL);
    clear(); id_jalr = 1; ex_reg_write = 1; ex_rd = 2;
    expect_out("jalr does not use rs2", NORMAL);
    clear(); id_branch = 1; ex_reg_write = 1; ex_rd = 0; id_rs1 = 0;
    expect_out("branch on x0", NORMAL);
    clear(); id_branch = 1; mem_mem_read = 1; mem_rd = 1;
    expect_out("branch needs load in MEM", STALL);
    clear(); id_jalr = 1; mem_mem_read = 1; mem_rd = 1;
    expect_out("jalr needs load in MEM", STALL);
    clear(); mem_mem_read = 1; mem_rd = 1;
    expect_out("load in MEM, normal instr in ID (forward)", NORMAL);
    clear(); id_branch = 1; mem_rd = 1;
    expect_out("ALU result in MEM, branch (forward to ID)", NORMAL);

    // ---- branch taken / jump ----
    clear(); id_branch = 1; id_take = 1;
    expect_out("branch taken", FLUSH);
    clear(); id_take = 1;
    expect_out("jal", FLUSH);
    clear(); id_branch = 1; id_take = 1; ex_reg_write = 1; ex_rd = 1;
    expect_out("taken but operand not ready -> stall wins", STALL);

    // ---- memory wait states ----
    clear(); imem_ready = 0;
    expect_out("instruction memory waiting", FREEZE);
    clear(); dmem_req = 1; dmem_ready = 0;
    expect_out("data memory waiting", FREEZE);
    clear(); dmem_req = 1; dmem_ready = 1;
    expect_out("data memory ready", NORMAL);
    clear(); dmem_req = 0; dmem_ready = 0;
    expect_out("no data request, ready low", NORMAL);
    clear(); imem_req = 0; imem_ready = 0;
    expect_out("no instruction request (reset)", NORMAL);
    clear(); imem_ready = 0; id_take = 1;
    expect_out("waiting + taken -> freeze wins", FREEZE);
    clear(); dmem_req = 1; dmem_ready = 0; ex_mem_read = 1; ex_rd = 1;
    expect_out("waiting + load-use -> freeze wins", FREEZE);

    // ---- random ----
    for (int i = 0; i < 10000; i++) begin
      id_rs1 = $urandom_range(0, 3);  id_rs2 = $urandom_range(0, 3);
      ex_rd  = $urandom_range(0, 3);  mem_rd = $urandom_range(0, 3);
      id_branch = $urandom; id_jalr = id_branch ? 1'b0 : 1'($urandom);
      id_take = $urandom;
      ex_reg_write = $urandom; ex_mem_read = ex_reg_write & 1'($urandom);
      mem_mem_read = $urandom;
      imem_req = 1;  imem_ready = ($urandom_range(0, 9) != 0);
      dmem_req = $urandom; dmem_ready = $urandom;
      expect_out("random", model());
    end

    if (errors == 0)
      $display("PASS  tb_hazard_unit (%0d checks)", checks);
    else
      $display("FAIL  tb_hazard_unit (%0d errors)", errors);
    $finish;
  end

endmodule
