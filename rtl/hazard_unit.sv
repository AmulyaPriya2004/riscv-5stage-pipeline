// Hazard detection unit (in ID, like the book's figure).
//
// Outputs PCWrite, IF/IDWrite, the bubble for ID/EX and IF.Flush.
// Cases, highest priority first:
//
//  1. Memory wait state: instruction or data memory has a request that
//     is not ready yet. The whole pipeline freezes until it is.
//
//  2. Stall (hold PC and IF/ID, bubble into ID/EX) when:
//     a) load-use: the instruction in EX is a load and the instruction
//        in ID reads its rd (the book's condition).
//     b) branch / jalr in ID needs a register that is written by the
//        instruction in EX. The result is not ready yet (1 stall for an
//        ALU instruction, a load also hits case c next cycle).
//     c) branch / jalr in ID needs a register that a load in MEM writes.
//        The data only arrives at the end of MEM.
//
//  3. Branch taken or jump in ID: IF.Flush turns the instruction that
//     was just fetched into a nop. PC loads the target.

module hazard_unit (
  // instruction in ID
  input  logic [4:0] id_rs1,
  input  logic [4:0] id_rs2,
  input  logic       id_branch,
  input  logic       id_jalr,
  input  logic       id_take,       // branch taken or jump

  // instruction in EX
  input  logic [4:0] ex_rd,
  input  logic       ex_reg_write,
  input  logic       ex_mem_read,

  // instruction in MEM
  input  logic [4:0] mem_rd,
  input  logic       mem_mem_read,

  // memory handshakes
  input  logic       imem_req,
  input  logic       imem_ready,
  input  logic       dmem_req,
  input  logic       dmem_ready,

  output logic       pc_write,      // PCWrite
  output logic       if_id_write,   // IF/IDWrite
  output logic       if_flush,      // IF.Flush
  output logic       id_ex_bubble,  // zero the control signals into ID/EX
  output logic       pipe_write     // ID/EX, EX/MEM and MEM/WB may update
);

  logic mem_stall;
  logic load_use;
  logic uses_rs1, uses_rs2;     // registers the ID stage compares
  logic branch_wait_ex;
  logic branch_wait_mem;
  logic stall;

  assign mem_stall = (imem_req && !imem_ready) || (dmem_req && !dmem_ready);

  // a) load-use
  assign load_use = ex_mem_read && (ex_rd != 5'd0) &&
                    ((ex_rd == id_rs1) || (ex_rd == id_rs2));

  // b) and c) branch operands not ready
  assign uses_rs1 = id_branch || id_jalr;
  assign uses_rs2 = id_branch;

  assign branch_wait_ex  = ex_reg_write && (ex_rd != 5'd0) &&
                           ((uses_rs1 && ex_rd == id_rs1) || (uses_rs2 && ex_rd == id_rs2));

  assign branch_wait_mem = mem_mem_read && (mem_rd != 5'd0) &&
                           ((uses_rs1 && mem_rd == id_rs1) || (uses_rs2 && mem_rd == id_rs2));

  assign stall = load_use || branch_wait_ex || branch_wait_mem;

  always_comb begin
    pc_write     = 1'b1;
    if_id_write  = 1'b1;
    if_flush     = 1'b0;
    id_ex_bubble = 1'b0;
    pipe_write   = 1'b1;

    if (mem_stall) begin
      pc_write    = 1'b0;
      if_id_write = 1'b0;
      pipe_write  = 1'b0;
    end else if (stall) begin
      pc_write     = 1'b0;
      if_id_write  = 1'b0;
      id_ex_bubble = 1'b1;
    end else if (id_take) begin
      if_flush = 1'b1;
    end
  end

endmodule
