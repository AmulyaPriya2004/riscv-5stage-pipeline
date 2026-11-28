// Top level: core + instruction memory + data memory.
// IMEM_WAIT / DMEM_WAIT set how many wait states each memory adds.
// retire pulses once for every finished instruction (performance counting).

module riscv_top #(
  parameter int IMEM_WAIT = 0,
  parameter int DMEM_WAIT = 0
) (
  input  logic clk,
  input  logic rst,
  output logic retire
);

  logic        imem_req;
  logic [31:0] imem_addr;
  logic [31:0] imem_rdata;
  logic        imem_ready;

  logic        dmem_req;
  logic        dmem_we;
  logic [3:0]  dmem_be;
  logic [31:0] dmem_addr;
  logic [31:0] dmem_wdata;
  logic [31:0] dmem_rdata;
  logic        dmem_ready;

  riscv_core u_core (
    .clk        (clk),
    .rst        (rst),
    .imem_req   (imem_req),
    .imem_addr  (imem_addr),
    .imem_rdata (imem_rdata),
    .imem_ready (imem_ready),
    .dmem_req   (dmem_req),
    .dmem_we    (dmem_we),
    .dmem_be    (dmem_be),
    .dmem_addr  (dmem_addr),
    .dmem_wdata (dmem_wdata),
    .dmem_rdata (dmem_rdata),
    .dmem_ready (dmem_ready),
    .retire     (retire)
  );

  instr_mem #(
    .DEPTH       (1024),
    .WAIT_STATES (IMEM_WAIT)
  ) u_imem (
    .clk   (clk),
    .rst   (rst),
    .req   (imem_req),
    .addr  (imem_addr),
    .rdata (imem_rdata),
    .ready (imem_ready)
  );

  data_mem #(
    .DEPTH       (1024),
    .WAIT_STATES (DMEM_WAIT)
  ) u_dmem (
    .clk   (clk),
    .rst   (rst),
    .req   (dmem_req),
    .we    (dmem_we),
    .be    (dmem_be),
    .addr  (dmem_addr),
    .wdata (dmem_wdata),
    .rdata (dmem_rdata),
    .ready (dmem_ready)
  );

endmodule
