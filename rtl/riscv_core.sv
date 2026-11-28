// Five-stage pipelined RV32I core, built like the final datapath of
// chapter 4 in Patterson & Hennessy (Figure 4.62):
//
//   IF  : PC, instruction memory, PC + 4 adder
//   ID  : control, register file, immediate generator, branch target
//         adder, branch comparator ("="), hazard detection unit
//   EX  : forwarding muxes, ALU control, ALU
//   MEM : data memory
//   WB  : MemtoReg mux
//
// Branches and jumps are decided in ID, so a taken branch only flushes
// the one instruction in IF.
//
// Naming: every signal starts with the stage that uses it
// (if_, id_, ex_, mem_, wb_). The pipeline registers turn id_x into ex_x
// and so on.

module riscv_core #(
  parameter logic [31:0] RESET_PC = 32'h0000_0000
) (
  input  logic        clk,
  input  logic        rst,

  // instruction memory
  output logic        imem_req,
  output logic [31:0] imem_addr,
  input  logic [31:0] imem_rdata,
  input  logic        imem_ready,

  // data memory
  output logic        dmem_req,
  output logic        dmem_we,
  output logic [3:0]  dmem_be,
  output logic [31:0] dmem_addr,
  output logic [31:0] dmem_wdata,
  input  logic [31:0] dmem_rdata,
  input  logic        dmem_ready,

  // one pulse for every instruction that finishes (like minstret),
  // used for performance counting
  output logic        retire
);

  import riscv_pkg::*;

  // ---------------- hazard control ----------------
  logic pc_write;
  logic if_id_write;
  logic if_flush;
  logic id_ex_bubble;
  logic pipe_write;

  // ---------------- IF ----------------
  logic [31:0] if_pc;
  logic [31:0] if_pc_plus4;
  logic [31:0] next_pc;
  logic        fetch_done;      // the fetch at the current PC already finished
  logic [31:0] fetch_instr_q;   // ... and this is the instruction it returned
  logic [31:0] if_instr;

  // ---------------- ID ----------------
  logic [31:0] id_pc;
  logic [31:0] id_instr;
  logic        id_valid;
  logic [6:0]  id_opcode;
  logic [4:0]  id_rs1, id_rs2, id_rd;
  logic [2:0]  id_funct3;
  logic        id_funct7_5;

  logic        id_reg_write, id_mem_read, id_mem_write, id_mem_to_reg;
  logic        id_alu_src, id_branch, id_jal, id_jalr;
  logic [1:0]  id_alu_op, id_alu_src_a;

  logic [31:0] id_rs1_data, id_rs2_data;
  logic [31:0] id_imm;
  logic        forward_id_a, forward_id_b;
  logic [31:0] id_cmp_a, id_cmp_b;         // branch comparator inputs
  logic        id_branch_cond;
  logic        id_take;                    // branch taken or jump
  logic [31:0] id_target;

  // ---------------- EX ----------------
  logic [31:0] ex_pc, ex_rs1_data, ex_rs2_data, ex_imm;
  logic [4:0]  ex_rs1, ex_rs2, ex_rd;
  logic [2:0]  ex_funct3;
  logic        ex_funct7_5;
  logic        ex_reg_write, ex_mem_to_reg, ex_mem_read, ex_mem_write;
  logic        ex_alu_src, ex_link, ex_valid;
  logic [1:0]  ex_alu_op, ex_alu_src_a;

  logic [1:0]  forward_a, forward_b;
  logic [31:0] ex_fwd_a, ex_fwd_b;         // rs1 / rs2 after forwarding
  logic [31:0] alu_a, alu_b;
  logic [3:0]  alu_ctrl;
  logic [31:0] alu_result;
  logic [31:0] ex_result;

  // ---------------- MEM ----------------
  logic [31:0] mem_alu_result, mem_store_data, mem_load_data;
  logic [4:0]  mem_rd;
  logic [2:0]  mem_funct3;
  logic        mem_reg_write, mem_mem_to_reg, mem_mem_read, mem_mem_write, mem_valid;

  // ---------------- WB ----------------
  logic [31:0] wb_alu_result, wb_load_data, wb_data;
  logic [4:0]  wb_rd;
  logic        wb_reg_write, wb_mem_to_reg, wb_valid;


  // ==========================================================
  // IF
  // ==========================================================

  assign if_pc_plus4 = if_pc + 32'd4;
  assign next_pc     = id_take ? id_target : if_pc_plus4;

  pc_reg #(.RESET_PC(RESET_PC)) u_pc (
    .clk      (clk),
    .rst      (rst),
    .pc_write (pc_write),
    .next_pc  (next_pc),
    .pc       (if_pc)
  );

  // An instruction fetch can finish while IF/ID is held (a stall, or the
  // data memory is still waiting). fetch_done keeps the instruction in
  // fetch_instr_q, so it is not fetched a second time. Holding IF/ID always
  // holds the PC too, so the kept instruction belongs to the current PC.
  always_ff @(posedge clk) begin
    if (rst || if_id_write)
      fetch_done <= 1'b0;
    else if (imem_req && imem_ready)
      fetch_done <= 1'b1;
  end

  always_ff @(posedge clk) begin
    if (imem_req && imem_ready)
      fetch_instr_q <= imem_rdata;
  end

  assign imem_req  = !rst && !fetch_done;
  assign imem_addr = if_pc;
  assign if_instr  = fetch_done ? fetch_instr_q : imem_rdata;

  if_id_reg u_if_id (
    .clk      (clk),
    .rst      (rst),
    .en       (if_id_write),
    .flush    (if_flush),
    .if_pc    (if_pc),
    .if_instr (if_instr),
    .id_pc    (id_pc),
    .id_instr (id_instr),
    .id_valid (id_valid)
  );


  // ==========================================================
  // ID
  // ==========================================================

  assign id_opcode   = id_instr[6:0];
  assign id_rd       = id_instr[11:7];
  assign id_funct3   = id_instr[14:12];
  assign id_rs1      = id_instr[19:15];
  assign id_rs2      = id_instr[24:20];
  assign id_funct7_5 = id_instr[30];

  control u_control (
    .opcode     (id_opcode),
    .reg_write  (id_reg_write),
    .mem_read   (id_mem_read),
    .mem_write  (id_mem_write),
    .mem_to_reg (id_mem_to_reg),
    .alu_src    (id_alu_src),
    .alu_op     (id_alu_op),
    .branch     (id_branch),
    .alu_src_a  (id_alu_src_a),
    .jal        (id_jal),
    .jalr       (id_jalr)
  );

  regfile u_regfile (
    .clk      (clk),
    .rst      (rst),
    .rs1_addr (id_rs1),
    .rs2_addr (id_rs2),
    .rs1_data (id_rs1_data),
    .rs2_data (id_rs2_data),
    .we       (wb_reg_write),
    .rd_addr  (wb_rd),
    .rd_data  (wb_data)
  );

  imm_gen u_imm_gen (
    .instr (id_instr),
    .imm   (id_imm)
  );

  // branch comparator, with forwarding from EX/MEM
  assign id_cmp_a = forward_id_a ? mem_alu_result : id_rs1_data;
  assign id_cmp_b = forward_id_b ? mem_alu_result : id_rs2_data;

  branch_unit u_branch (
    .a      (id_cmp_a),
    .b      (id_cmp_b),
    .funct3 (id_funct3),
    .taken  (id_branch_cond)
  );

  // branch target adder (pc + imm). The immediate already has the
  // "shift left 1" built in, imm_gen puts the zero in bit 0.
  // jalr jumps to rs1 + imm with bit 0 cleared.
  assign id_target = id_jalr ? ((id_cmp_a + id_imm) & ~32'd1)
                             : (id_pc + id_imm);

  assign id_take = (id_branch && id_branch_cond) || id_jal || id_jalr;

  hazard_unit u_hazard (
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

  id_ex_reg u_id_ex (
    .clk           (clk),
    .rst           (rst),
    .en            (pipe_write),
    .bubble        (id_ex_bubble),
    .id_pc         (id_pc),
    .id_rs1_data   (id_rs1_data),
    .id_rs2_data   (id_rs2_data),
    .id_imm        (id_imm),
    .id_rs1        (id_rs1),
    .id_rs2        (id_rs2),
    .id_rd         (id_rd),
    .id_funct3     (id_funct3),
    .id_funct7_5   (id_funct7_5),
    .id_reg_write  (id_reg_write),
    .id_mem_to_reg (id_mem_to_reg),
    .id_mem_read   (id_mem_read),
    .id_mem_write  (id_mem_write),
    .id_alu_src    (id_alu_src),
    .id_alu_op     (id_alu_op),
    .id_alu_src_a  (id_alu_src_a),
    .id_link       (id_jal || id_jalr),
    .id_valid      (id_valid),
    .ex_pc         (ex_pc),
    .ex_rs1_data   (ex_rs1_data),
    .ex_rs2_data   (ex_rs2_data),
    .ex_imm        (ex_imm),
    .ex_rs1        (ex_rs1),
    .ex_rs2        (ex_rs2),
    .ex_rd         (ex_rd),
    .ex_funct3     (ex_funct3),
    .ex_funct7_5   (ex_funct7_5),
    .ex_reg_write  (ex_reg_write),
    .ex_mem_to_reg (ex_mem_to_reg),
    .ex_mem_read   (ex_mem_read),
    .ex_mem_write  (ex_mem_write),
    .ex_alu_src    (ex_alu_src),
    .ex_alu_op     (ex_alu_op),
    .ex_alu_src_a  (ex_alu_src_a),
    .ex_link       (ex_link),
    .ex_valid      (ex_valid)
  );


  // ==========================================================
  // EX
  // ==========================================================

  forwarding_unit u_forward (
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

  // ForwardA / ForwardB muxes
  always_comb begin
    case (forward_a)
      FWD_MEM: ex_fwd_a = mem_alu_result;
      FWD_WB:  ex_fwd_a = wb_data;
      default: ex_fwd_a = ex_rs1_data;
    endcase

    case (forward_b)
      FWD_MEM: ex_fwd_b = mem_alu_result;
      FWD_WB:  ex_fwd_b = wb_data;
      default: ex_fwd_b = ex_rs2_data;
    endcase
  end

  // ALU operand A: rs1, or pc for auipc, or zero for lui
  always_comb begin
    case (ex_alu_src_a)
      SRC_A_PC:   alu_a = ex_pc;
      SRC_A_ZERO: alu_a = 32'd0;
      default:    alu_a = ex_fwd_a;
    endcase
  end

  // ALUSrc mux
  assign alu_b = ex_alu_src ? ex_imm : ex_fwd_b;

  alu_control u_alu_control (
    .alu_op   (ex_alu_op),
    .funct3   (ex_funct3),
    .funct7_5 (ex_funct7_5),
    .alu_ctrl (alu_ctrl)
  );

  alu u_alu (
    .a      (alu_a),
    .b      (alu_b),
    .alu_op (alu_ctrl),
    .result (alu_result)
  );

  // jal / jalr write the return address pc + 4
  assign ex_result = ex_link ? (ex_pc + 32'd4) : alu_result;

  ex_mem_reg u_ex_mem (
    .clk            (clk),
    .rst            (rst),
    .en             (pipe_write),
    .ex_alu_result  (ex_result),
    .ex_store_data  (ex_fwd_b),
    .ex_rd          (ex_rd),
    .ex_funct3      (ex_funct3),
    .ex_reg_write   (ex_reg_write),
    .ex_mem_to_reg  (ex_mem_to_reg),
    .ex_mem_read    (ex_mem_read),
    .ex_mem_write   (ex_mem_write),
    .ex_valid       (ex_valid),
    .mem_alu_result (mem_alu_result),
    .mem_store_data (mem_store_data),
    .mem_rd         (mem_rd),
    .mem_funct3     (mem_funct3),
    .mem_reg_write  (mem_reg_write),
    .mem_mem_to_reg (mem_mem_to_reg),
    .mem_mem_read   (mem_mem_read),
    .mem_mem_write  (mem_mem_write),
    .mem_valid      (mem_valid)
  );


  // ==========================================================
  // MEM
  // ==========================================================

  // The data access can finish (ready) while the pipeline is still frozen
  // because the instruction memory is waiting. dmem_done remembers that,
  // so the access is not sent a second time (a store to an output device
  // must happen only once), and dmem_rdata_q keeps the load data until the
  // pipeline moves on.
  logic        dmem_done;
  logic [31:0] dmem_rdata_q;
  logic [31:0] mem_rdata;

  always_ff @(posedge clk) begin
    if (rst || pipe_write)
      dmem_done <= 1'b0;
    else if (dmem_req && dmem_ready)
      dmem_done <= 1'b1;
  end

  always_ff @(posedge clk) begin
    if (dmem_req && dmem_ready)
      dmem_rdata_q <= dmem_rdata;
  end

  assign dmem_req  = (mem_mem_read || mem_mem_write) && !dmem_done && !rst;
  assign dmem_we   = mem_mem_write;
  assign dmem_addr = mem_alu_result;
  assign mem_rdata = dmem_done ? dmem_rdata_q : dmem_rdata;

  load_store_unit u_lsu (
    .funct3      (mem_funct3),
    .byte_offset (mem_alu_result[1:0]),
    .store_data  (mem_store_data),
    .wdata       (dmem_wdata),
    .byte_en     (dmem_be),
    .rdata       (mem_rdata),
    .load_data   (mem_load_data)
  );

  mem_wb_reg u_mem_wb (
    .clk            (clk),
    .rst            (rst),
    .en             (pipe_write),
    .mem_alu_result (mem_alu_result),
    .mem_load_data  (mem_load_data),
    .mem_rd         (mem_rd),
    .mem_reg_write  (mem_reg_write),
    .mem_mem_to_reg (mem_mem_to_reg),
    .mem_valid      (mem_valid),
    .wb_alu_result  (wb_alu_result),
    .wb_load_data   (wb_load_data),
    .wb_rd          (wb_rd),
    .wb_reg_write   (wb_reg_write),
    .wb_mem_to_reg  (wb_mem_to_reg),
    .wb_valid       (wb_valid)
  );


  // ==========================================================
  // WB
  // ==========================================================

  // MemtoReg mux
  assign wb_data = wb_mem_to_reg ? wb_load_data : wb_alu_result;

  // An instruction is finished when it leaves WB. While the pipeline is
  // frozen it stays in WB, so it is only counted when the pipeline moves.
  // Nothing finishes on a reset edge.
  assign retire = wb_valid && pipe_write && !rst;

endmodule
