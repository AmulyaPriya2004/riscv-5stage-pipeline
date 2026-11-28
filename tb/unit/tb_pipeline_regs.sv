// Tests for the PC and the four pipeline registers:
//   - reset values
//   - load when enabled, hold when not
//   - IF/ID flush gives a nop (only when enabled)
//   - ID/EX bubble clears the control signals but not the data
//   - the valid bit (used to count finished instructions) follows the
//     instruction, and is cleared by flush, bubble and reset

module tb_pipeline_regs;

  import riscv_pkg::*;

  logic clk = 1'b0;
  logic rst = 1'b1;
  int   errors = 0;
  int   checks = 0;

  always #5 clk = ~clk;

  // 128 bits: wide enough for the largest group of fields compared below
  // (an earlier 64-bit version silently cut off the upper bits)
  task expect_eq(input string name, input logic [127:0] got, input logic [127:0] expected);
    checks++;
    if (got !== expected) begin
      $display("  %s: got %0h, expected %0h", name, got, expected);
      errors++;
    end
  endtask

  // ---------------- PC ----------------
  logic        pc_write = 0;
  logic [31:0] next_pc  = 0;
  logic [31:0] pc;

  pc_reg #(.RESET_PC(32'h0000_0100)) u_pc (
    .clk(clk), .rst(rst), .pc_write(pc_write), .next_pc(next_pc), .pc(pc)
  );

  // ---------------- IF/ID ----------------
  logic        ifid_en = 0, ifid_flush = 0;
  logic [31:0] if_pc = 0, if_instr = 0, id_pc, id_instr;
  logic        id_valid;

  if_id_reg u_if_id (
    .clk(clk), .rst(rst), .en(ifid_en), .flush(ifid_flush),
    .if_pc(if_pc), .if_instr(if_instr), .id_pc(id_pc), .id_instr(id_instr), .id_valid(id_valid)
  );

  // ---------------- ID/EX ----------------
  logic        idex_en = 0, idex_bubble = 0;
  logic [31:0] d_pc = 0, d_rs1_data = 0, d_rs2_data = 0, d_imm = 0;
  logic [4:0]  d_rs1 = 0, d_rs2 = 0, d_rd = 0;
  logic [2:0]  d_funct3 = 0;
  logic        d_funct7_5 = 0;
  logic        d_reg_write = 0, d_mem_to_reg = 0, d_mem_read = 0, d_mem_write = 0;
  logic        d_alu_src = 0, d_link = 0;
  logic [1:0]  d_alu_op = 0, d_alu_src_a = 0;

  logic [31:0] q_pc, q_rs1_data, q_rs2_data, q_imm;
  logic [4:0]  q_rs1, q_rs2, q_rd;
  logic [2:0]  q_funct3;
  logic        q_funct7_5;
  logic        q_reg_write, q_mem_to_reg, q_mem_read, q_mem_write, q_alu_src, q_link;
  logic [1:0]  q_alu_op, q_alu_src_a;
  logic        d_valid = 0, q_valid;

  id_ex_reg u_id_ex (
    .clk(clk), .rst(rst), .en(idex_en), .bubble(idex_bubble),
    .id_pc(d_pc), .id_rs1_data(d_rs1_data), .id_rs2_data(d_rs2_data), .id_imm(d_imm),
    .id_rs1(d_rs1), .id_rs2(d_rs2), .id_rd(d_rd), .id_funct3(d_funct3), .id_funct7_5(d_funct7_5),
    .id_reg_write(d_reg_write), .id_mem_to_reg(d_mem_to_reg), .id_mem_read(d_mem_read),
    .id_mem_write(d_mem_write), .id_alu_src(d_alu_src), .id_alu_op(d_alu_op),
    .id_alu_src_a(d_alu_src_a), .id_link(d_link), .id_valid(d_valid),
    .ex_pc(q_pc), .ex_rs1_data(q_rs1_data), .ex_rs2_data(q_rs2_data), .ex_imm(q_imm),
    .ex_rs1(q_rs1), .ex_rs2(q_rs2), .ex_rd(q_rd), .ex_funct3(q_funct3), .ex_funct7_5(q_funct7_5),
    .ex_reg_write(q_reg_write), .ex_mem_to_reg(q_mem_to_reg), .ex_mem_read(q_mem_read),
    .ex_mem_write(q_mem_write), .ex_alu_src(q_alu_src), .ex_alu_op(q_alu_op),
    .ex_alu_src_a(q_alu_src_a), .ex_link(q_link), .ex_valid(q_valid)
  );

  // ---------------- EX/MEM ----------------
  logic        exmem_en = 0;
  logic [31:0] e_alu = 0, e_store = 0;
  logic [4:0]  e_rd = 0;
  logic [2:0]  e_funct3 = 0;
  logic        e_rw = 0, e_m2r = 0, e_mr = 0, e_mw = 0;
  logic [31:0] m_alu, m_store;
  logic [4:0]  m_rd;
  logic [2:0]  m_funct3;
  logic        m_rw, m_m2r, m_mr, m_mw;
  logic        e_valid = 0, m_valid;

  ex_mem_reg u_ex_mem (
    .clk(clk), .rst(rst), .en(exmem_en),
    .ex_alu_result(e_alu), .ex_store_data(e_store), .ex_rd(e_rd), .ex_funct3(e_funct3),
    .ex_reg_write(e_rw), .ex_mem_to_reg(e_m2r), .ex_mem_read(e_mr), .ex_mem_write(e_mw), .ex_valid(e_valid),
    .mem_alu_result(m_alu), .mem_store_data(m_store), .mem_rd(m_rd), .mem_funct3(m_funct3),
    .mem_reg_write(m_rw), .mem_mem_to_reg(m_m2r), .mem_mem_read(m_mr), .mem_mem_write(m_mw), .mem_valid(m_valid)
  );

  // ---------------- MEM/WB ----------------
  logic        memwb_en = 0;
  logic [31:0] w_alu_in = 0, w_load_in = 0;
  logic [4:0]  w_rd_in = 0;
  logic        w_rw_in = 0, w_m2r_in = 0;
  logic [31:0] w_alu, w_load;
  logic [4:0]  w_rd;
  logic        w_rw, w_m2r;
  logic        w_valid_in = 0, w_valid;

  mem_wb_reg u_mem_wb (
    .clk(clk), .rst(rst), .en(memwb_en),
    .mem_alu_result(w_alu_in), .mem_load_data(w_load_in), .mem_rd(w_rd_in),
    .mem_reg_write(w_rw_in), .mem_mem_to_reg(w_m2r_in), .mem_valid(w_valid_in),
    .wb_alu_result(w_alu), .wb_load_data(w_load), .wb_rd(w_rd),
    .wb_reg_write(w_rw), .wb_mem_to_reg(w_m2r), .wb_valid(w_valid)
  );

  // set every ID/EX input to something random, with all control bits on
  task random_id_ex_inputs();
    d_pc = $urandom; d_rs1_data = $urandom; d_rs2_data = $urandom; d_imm = $urandom;
    d_rs1 = $urandom; d_rs2 = $urandom; d_rd = $urandom; d_funct3 = $urandom; d_funct7_5 = 1;
    d_reg_write = 1; d_mem_to_reg = 1; d_mem_read = 1; d_mem_write = 1;
    d_alu_src = 1; d_alu_op = 2'b11; d_alu_src_a = 2'b10; d_link = 1; d_valid = 1;
  endtask

  initial begin
    @(negedge clk);

    // ---- reset values ----
    expect_eq("pc reset",        pc, 32'h100);
    expect_eq("if/id instr reset", id_instr, NOP);
    expect_eq("valid bits reset", {id_valid, q_valid, m_valid, w_valid}, 0);
    expect_eq("id/ex control reset",
              {q_reg_write, q_mem_to_reg, q_mem_read, q_mem_write, q_alu_src, q_alu_op, q_alu_src_a, q_link}, 0);
    expect_eq("ex/mem control reset", {m_rw, m_m2r, m_mr, m_mw}, 0);
    expect_eq("mem/wb control reset", {w_rw, w_m2r}, 0);
    rst = 1'b0;

    // ---- PC ----
    next_pc = 32'h0000_0200; pc_write = 1;
    @(negedge clk);
    expect_eq("pc load", pc, 32'h200);
    next_pc = 32'h0000_0300; pc_write = 0;
    @(negedge clk);
    expect_eq("pc hold", pc, 32'h200);

    // ---- IF/ID ----
    if_pc = 32'h44; if_instr = 32'h00A00513; ifid_en = 1; ifid_flush = 0;
    @(negedge clk);
    expect_eq("if/id load pc", id_pc, 32'h44);
    expect_eq("if/id load instr", id_instr, 32'h00A00513);
    expect_eq("if/id valid after load", id_valid, 1);
    if_pc = 32'h48; if_instr = 32'h12345678; ifid_en = 0;
    @(negedge clk);
    expect_eq("if/id hold", id_instr, 32'h00A00513);
    ifid_en = 0; ifid_flush = 1;
    @(negedge clk);
    expect_eq("if/id flush ignored when not enabled", id_instr, 32'h00A00513);
    ifid_en = 1; ifid_flush = 1;
    @(negedge clk);
    expect_eq("if/id flush", id_instr, NOP);
    expect_eq("if/id flush clears valid", id_valid, 0);
    ifid_flush = 0;

    // ---- ID/EX ----
    random_id_ex_inputs();
    idex_en = 1; idex_bubble = 0;
    @(negedge clk);
    expect_eq("id/ex data", {q_pc, q_rs1_data, q_rs2_data}, {d_pc, d_rs1_data, d_rs2_data});
    expect_eq("id/ex imm/regs", {q_imm, q_rs1, q_rs2, q_rd, q_funct3, q_funct7_5},
              {d_imm, d_rs1, d_rs2, d_rd, d_funct3, d_funct7_5});
    expect_eq("id/ex control",
              {q_reg_write, q_mem_to_reg, q_mem_read, q_mem_write, q_alu_src, q_alu_op, q_alu_src_a, q_link},
              {1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 2'b11, 2'b10, 1'b1});
    expect_eq("id/ex valid", q_valid, 1);

    idex_en = 0;
    d_pc = 32'hDEAD; d_reg_write = 0;
    @(negedge clk);
    expect_eq("id/ex hold data", q_pc == 32'hDEAD, 0);
    expect_eq("id/ex hold control", q_reg_write, 1);

    random_id_ex_inputs();
    idex_en = 1; idex_bubble = 1;
    @(negedge clk);
    expect_eq("id/ex bubble clears control",
              {q_reg_write, q_mem_to_reg, q_mem_read, q_mem_write, q_alu_src, q_alu_op, q_alu_src_a, q_link}, 0);
    expect_eq("id/ex bubble still loads data", q_pc, d_pc);
    expect_eq("id/ex bubble clears valid", q_valid, 0);

    idex_en = 0; idex_bubble = 1;
    random_id_ex_inputs();
    @(negedge clk);
    expect_eq("id/ex bubble ignored when not enabled", q_pc == d_pc, 0);
    idex_bubble = 0;

    // ---- EX/MEM ----
    e_alu = $urandom; e_store = $urandom; e_rd = 5'd17; e_funct3 = 3'b101;
    e_rw = 1; e_m2r = 1; e_mr = 1; e_mw = 1; e_valid = 1; exmem_en = 1;
    @(negedge clk);
    expect_eq("ex/mem load", {m_alu, m_store, m_rd, m_funct3, m_rw, m_m2r, m_mr, m_mw},
              {e_alu, e_store, e_rd, e_funct3, 4'b1111});
    expect_eq("ex/mem valid", m_valid, 1);
    exmem_en = 0; e_alu = 0; e_rw = 0;
    @(negedge clk);
    expect_eq("ex/mem hold", {m_rw, m_alu == 0}, {1'b1, 1'b0});

    // ---- MEM/WB ----
    w_alu_in = $urandom; w_load_in = $urandom; w_rd_in = 5'd3; w_rw_in = 1; w_m2r_in = 1; w_valid_in = 1; memwb_en = 1;
    @(negedge clk);
    expect_eq("mem/wb load", {w_alu, w_load, w_rd, w_rw, w_m2r},
              {w_alu_in, w_load_in, w_rd_in, 2'b11});
    expect_eq("mem/wb valid", w_valid, 1);
    memwb_en = 0; w_rw_in = 0; w_rd_in = 0; w_valid_in = 0;
    @(negedge clk);
    expect_eq("mem/wb hold", {w_rd, w_rw, w_valid}, {5'd3, 1'b1, 1'b1});

    // ---- every data bit: all ones, then all zeros ----
    // (random values alone can miss a bit that happens to be 0 in them)
    for (int k = 0; k < 2; k++) begin
      logic [31:0] v;
      v = (k == 0) ? 32'hFFFF_FFFF : 32'h0000_0000;
      if_pc = v; if_instr = v; ifid_en = 1; ifid_flush = 0;
      d_pc = v; d_rs1_data = v; d_rs2_data = v; d_imm = v; idex_en = 1; idex_bubble = 0;
      e_alu = v; e_store = v; exmem_en = 1;
      w_alu_in = v; w_load_in = v; memwb_en = 1;
      @(negedge clk);
      expect_eq($sformatf("all bits %h if/id", v),  {id_pc, id_instr}, {v, v});
      expect_eq($sformatf("all bits %h id/ex", v),  {q_pc, q_rs1_data, q_rs2_data, q_imm}, {v, v, v, v});
      expect_eq($sformatf("all bits %h ex/mem", v), {m_alu, m_store}, {v, v});
      expect_eq($sformatf("all bits %h mem/wb", v), {w_alu, w_load}, {v, v});
    end
    ifid_en = 0; idex_en = 0; exmem_en = 0; memwb_en = 0;

    // ---- reset in the middle clears control everywhere ----
    rst = 1;
    @(negedge clk);
    expect_eq("reset again: pc", pc, 32'h100);
    expect_eq("reset again: control",
              {q_reg_write, q_mem_read, q_mem_write, m_rw, m_mr, m_mw, w_rw}, 0);
    expect_eq("reset again: valid", {id_valid, q_valid, m_valid, w_valid}, 0);
    rst = 0;

    if (errors == 0)
      $display("PASS  tb_pipeline_regs (%0d checks)", checks);
    else
      $display("FAIL  tb_pipeline_regs (%0d errors)", errors);
    $finish;
  end

endmodule
