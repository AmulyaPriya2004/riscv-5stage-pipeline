// System testbench: runs one program on the core.
//
//   vvp build/sim_w0_0 +HEX=prog.hex                program in instruction memory
//                      +DHEX=prog.data.hex          (optional) initial data memory
//                      +TRACE                       print every register write
//                      +STATS                       print hazard counters at the end
//                      (a PERF line with cycles, instructions and CPI is always printed)
//                      +VCD                         dump build/wave.vcd
//                      +MAX_CYCLES=n                timeout (default 200000)
//
// The program reports its result by storing to TOHOST (0xFFC):
// 1 means pass, anything else is (check << 1) | 1.
// A store to CONSOLE (0xFF8) prints one character (used by the C programs).
//
// While the program runs, two checkers watch the core:
//  - memory protocol: addr / we / be / wdata must not change while a
//    request is waiting for ready
//  - register x0 must stay zero

module tb_top;

  parameter int IMEM_WAIT = 0;
  parameter int DMEM_WAIT = 0;

  localparam logic [31:0] TOHOST  = 32'h0000_0FFC;
  localparam logic [31:0] CONSOLE = 32'h0000_0FF8;

  logic clk = 1'b0;
  logic rst = 1'b1;

  always #5 clk = ~clk;

  riscv_top #(
    .IMEM_WAIT (IMEM_WAIT),
    .DMEM_WAIT (DMEM_WAIT)
  ) dut (
    .clk    (clk),
    .rst    (rst),
    .retire ()
  );

  string hex_file;
  string data_file;
  bit    trace;
  bit    stats;
  int    max_cycles = 200000;
  int    cycles     = 0;
  int    errors     = 0;

  // ---------------- setup ----------------
  initial begin
    if (!$value$plusargs("HEX=%s", hex_file)) begin
      $display("ERROR: no program given, use +HEX=<file>");
      $finish;
    end
    void'($value$plusargs("MAX_CYCLES=%d", max_cycles));
    trace = $test$plusargs("TRACE");
    stats = $test$plusargs("STATS");

    if ($test$plusargs("VCD")) begin
      $dumpfile("build/wave.vcd");
      $dumpvars(0, tb_top);
    end

    $readmemh(hex_file, dut.u_imem.mem);
    if ($value$plusargs("DHEX=%s", data_file))
      $readmemh(data_file, dut.u_dmem.mem);

    // release reset on a falling edge, away from the rising edge the design uses
    repeat (3) @(posedge clk);
    @(negedge clk);
    rst = 1'b0;
  end

  // ---------------- performance counters ----------------
  // Every cycle falls into exactly one group, so
  //   cycles = instret + load_use + branch_stall + flush + mem_freeze + (pipeline fill / drain)
  int n_instret      = 0;  // finished instructions (retire pulses)
  int n_stall_lu     = 0;  // stall cycles: load-use
  int n_stall_br     = 0;  // stall cycles: branch operand not ready (and not a load-use)
  int n_flush_cyc    = 0;  // cycles lost to IF.Flush (taken branch / jump)
  int n_freeze       = 0;  // cycles the pipeline was frozen by a memory wait state

  // ---------------- hazard counters (functional coverage) ----------------
  int n_fwd_ex_mem   = 0;  // EX operand taken from EX/MEM
  int n_fwd_ex_wb    = 0;  // EX operand taken from MEM/WB
  int n_fwd_id       = 0;  // branch comparator operand taken from EX/MEM
  int n_load_use     = 0;  // load-use stall cycles
  int n_br_stall_ex  = 0;  // branch waiting for an ALU result in EX
  int n_br_stall_mem = 0;  // branch waiting for a load in MEM
  int n_flush        = 0;  // IF.Flush (taken branch / jump)
  int n_imem_wait    = 0;  // cycles waiting for instruction memory
  int n_dmem_wait    = 0;  // cycles waiting for data memory

  // called once per cycle from the main block below, before the end-of-test
  // check, so the numbers are exact and the same on every simulator
  task count_cycle();
    if (dut.retire) n_instret++;

    if (!dut.u_core.pipe_write)
      n_freeze++;
    else if (dut.u_core.u_hazard.load_use)
      n_stall_lu++;
    else if (dut.u_core.u_hazard.branch_wait_ex || dut.u_core.u_hazard.branch_wait_mem)
      n_stall_br++;
    else if (dut.u_core.if_flush)
      n_flush_cyc++;

    if (dut.u_core.pipe_write) begin
      if (dut.u_core.forward_a == 2'b10 || dut.u_core.forward_b == 2'b10) n_fwd_ex_mem++;
      if (dut.u_core.forward_a == 2'b01 || dut.u_core.forward_b == 2'b01) n_fwd_ex_wb++;
      if (!dut.u_core.u_hazard.stall &&
          ((dut.u_core.forward_id_a && (dut.u_core.id_branch || dut.u_core.id_jalr)) ||
           (dut.u_core.forward_id_b && dut.u_core.id_branch)))
        n_fwd_id++;
      if (dut.u_core.u_hazard.load_use)        n_load_use++;
      if (dut.u_core.u_hazard.branch_wait_ex)  n_br_stall_ex++;
      if (dut.u_core.u_hazard.branch_wait_mem) n_br_stall_mem++;
      if (dut.u_core.if_flush)                 n_flush++;
    end
    if (dut.imem_req && !dut.imem_ready) n_imem_wait++;
    if (dut.dmem_req && !dut.dmem_ready) n_dmem_wait++;
  endtask

  // ---------------- checkers ----------------
  logic        imem_waiting = 1'b0;
  logic [31:0] imem_addr_q;
  logic        dmem_waiting = 1'b0;
  logic [31:0] dmem_addr_q;
  logic [31:0] dmem_wdata_q;
  logic [3:0]  dmem_be_q;
  logic        dmem_we_q;

  always @(posedge clk) begin
    if (!rst) begin
      // a request that is waiting must stay the same until ready
      if (imem_waiting && (!dut.imem_req || dut.imem_addr !== imem_addr_q)) begin
        $display("ERROR: instruction request changed while waiting (cycle %0d)", cycles);
        errors++;
      end
      if (dmem_waiting && (!dut.dmem_req || dut.dmem_addr !== dmem_addr_q ||
                           dut.dmem_we !== dmem_we_q ||
                           (dmem_we_q && (dut.dmem_be !== dmem_be_q ||
                                          dut.dmem_wdata !== dmem_wdata_q)))) begin
        $display("ERROR: data request changed while waiting (cycle %0d)", cycles);
        errors++;
      end

      if (dut.u_core.u_regfile.regs[0] !== 32'd0) begin
        $display("ERROR: x0 is %08h (cycle %0d)", dut.u_core.u_regfile.regs[0], cycles);
        errors++;
      end

      imem_waiting <= dut.imem_req && !dut.imem_ready;
      imem_addr_q  <= dut.imem_addr;
      dmem_waiting <= dut.dmem_req && !dut.dmem_ready;
      dmem_addr_q  <= dut.dmem_addr;
      dmem_we_q    <= dut.dmem_we;
      dmem_be_q    <= dut.dmem_be;
      dmem_wdata_q <= dut.dmem_wdata;
    end
  end

  // ---------------- run / end of test ----------------
  task print_stats();
    $display("STATS fwd_ex_mem=%0d fwd_ex_wb=%0d fwd_id=%0d load_use=%0d br_stall_ex=%0d br_stall_mem=%0d flush=%0d imem_wait=%0d dmem_wait=%0d",
             n_fwd_ex_mem, n_fwd_ex_wb, n_fwd_id, n_load_use, n_br_stall_ex,
             n_br_stall_mem, n_flush, n_imem_wait, n_dmem_wait);
  endtask

  // CPI with three decimals, using integer math only
  task print_perf();
    int cpi_x1000;
    cpi_x1000 = (n_instret > 0) ? (cycles * 1000) / n_instret : 0;
    $display("PERF cycles=%0d instret=%0d cpi=%0d.%03d load_use=%0d branch_stall=%0d flush=%0d mem_freeze=%0d",
             cycles, n_instret, cpi_x1000 / 1000, cpi_x1000 % 1000,
             n_stall_lu, n_stall_br, n_flush_cyc, n_freeze);
  endtask

  always @(posedge clk) begin
    if (!rst) begin
      cycles++;
      count_cycle();

      // print register writes (only once, not again while the pipeline is frozen)
      if (trace && dut.u_core.pipe_write &&
          dut.u_core.wb_reg_write && dut.u_core.wb_rd != 5'd0)
        $display("%6d  x%-2d <= %08h", cycles, dut.u_core.wb_rd, dut.u_core.wb_data);

      // simulation console: print the character
      if (dut.dmem_req && dut.dmem_we && dut.dmem_ready && dut.dmem_addr == CONSOLE) begin
        $write("%c", dut.dmem_wdata[7:0]);
        $fflush;
      end

      if (dut.dmem_req && dut.dmem_we && dut.dmem_ready && dut.dmem_addr == TOHOST) begin
        if (stats)
          print_stats();
        print_perf();
        if (dut.dmem_wdata == 32'd1 && errors == 0)
          $display("PASS  %-44s %6d cycles  (imem wait %0d, dmem wait %0d)",
                   hex_file, cycles, IMEM_WAIT, DMEM_WAIT);
        else if (dut.dmem_wdata == 32'd1)
          $display("FAIL  %-44s %0d checker errors  (imem wait %0d, dmem wait %0d)",
                   hex_file, errors, IMEM_WAIT, DMEM_WAIT);
        else
          $display("FAIL  %-44s check %0d failed  (imem wait %0d, dmem wait %0d)",
                   hex_file, dut.dmem_wdata >> 1, IMEM_WAIT, DMEM_WAIT);
        $finish;
      end

      if (cycles >= max_cycles) begin
        $display("FAIL  %-44s timeout after %0d cycles  (imem wait %0d, dmem wait %0d)",
                 hex_file, cycles, IMEM_WAIT, DMEM_WAIT);
        $finish;
      end
    end
  end

endmodule
