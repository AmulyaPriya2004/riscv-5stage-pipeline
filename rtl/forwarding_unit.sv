// Forwarding unit.
//
// EX forwarding (book, "Data Hazards: Forwarding versus Stalling"):
// the source registers of the instruction in EX are compared with the
// destination registers in EX/MEM and MEM/WB. EX/MEM has priority
// because it holds the newer result.
//
// ID forwarding (needed because branches are decided in ID): the branch
// comparator can take a result from EX/MEM. A result in MEM/WB does not
// need forwarding, the register file already passes it through.
// Cases where the value is not ready yet (ALU result still in EX, load
// still in MEM) are stalled by the hazard detection unit.

module forwarding_unit (
  // registers read by the instruction in EX
  input  logic [4:0] ex_rs1,
  input  logic [4:0] ex_rs2,
  // registers read by the instruction in ID
  input  logic [4:0] id_rs1,
  input  logic [4:0] id_rs2,

  input  logic       mem_reg_write,
  input  logic [4:0] mem_rd,
  input  logic       wb_reg_write,
  input  logic [4:0] wb_rd,

  output logic [1:0] forward_a,      // ForwardA
  output logic [1:0] forward_b,      // ForwardB
  output logic       forward_id_a,   // branch comparator input A from EX/MEM
  output logic       forward_id_b    // branch comparator input B from EX/MEM
);

  import riscv_pkg::*;

  always_comb begin
    if (mem_reg_write && mem_rd != 5'd0 && mem_rd == ex_rs1)
      forward_a = FWD_MEM;
    else if (wb_reg_write && wb_rd != 5'd0 && wb_rd == ex_rs1)
      forward_a = FWD_WB;
    else
      forward_a = FWD_NONE;
  end

  always_comb begin
    if (mem_reg_write && mem_rd != 5'd0 && mem_rd == ex_rs2)
      forward_b = FWD_MEM;
    else if (wb_reg_write && wb_rd != 5'd0 && wb_rd == ex_rs2)
      forward_b = FWD_WB;
    else
      forward_b = FWD_NONE;
  end

  assign forward_id_a = mem_reg_write && mem_rd != 5'd0 && mem_rd == id_rs1;
  assign forward_id_b = mem_reg_write && mem_rd != 5'd0 && mem_rd == id_rs2;

endmodule
