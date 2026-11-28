// System testbench: runs one program on the core.
//
//   vvp build/sim_w0_0 +HEX=prog.hex                program in instruction memory
//                      +DHEX=prog.data.hex          (optional) initial data memory
//                      +CONSOLE=out.txt             (optional) console output to a file
//                                                   instead of the screen
//                      +TRACE                       print every register write
//                      +STATS                       print hazard counters at the end
//                      +VCD                         dump build/wave.vcd
//                      +MAX_CYCLES=n                timeout (default 200000)
//                      +RESET_AT=n                  reset the core again after n cycles
//                                                   (the program then starts over; a
//                                                   "RESET applied=0/1" line says if the
//                                                   reset happened before the program ended)
//                      +SELFTEST_BE_X               self-test of the testbench: forces an
//                                                   unknown byte enable, the run must FAIL
//
// End of a program: it stores its result to TOHOST (0xFFC) with sw.
// 1 means pass, anything else is (check << 1) | 1. The run ends when that
// store instruction leaves WB, so every instruction up to and including it
// is counted, whatever the memory timing.
// A store to CONSOLE (0xFF8) prints one character (used by the C programs).
//
// The result is printed as exactly one line starting with PASS or FAIL,
// followed by a PERF line (cycles, instructions, CPI, lost cycles).
//
// Checkers that run all the time:
//  - memory protocol: a waiting request must not change until ready
//  - register x0 must stay zero
//  - TOHOST must be written with all 4 byte enables, CONSOLE with byte 0
//  - while reset is high there is no data request and no retire pulse
//  - every cycle: the core's valid bit in WB and its retire output match the
//    testbench's own copy of the pipeline
//  - a finished fetch that is kept (IF/ID held) is not requested again

module tb_top;

  parameter int IMEM_WAIT = 0;
  parameter int DMEM_WAIT = 0;

  localparam logic [31:0] TOHOST  = 32'h0000_0FFC;
  localparam logic [31:0] CONSOLE = 32'h0000_0FF8;

  // what is in a pipeline slot (testbench copy, used to explain lost cycles)
  localparam int T_REAL     = 0;   // a real instruction
  localparam int T_FILL     = 1;   // empty since reset
  localparam int T_LOAD_USE = 2;   // bubble from a load-use stall
  localparam int T_BRANCH   = 3;   // bubble from a branch stall
  localparam int T_FLUSH    = 4;   // instruction removed by IF.Flush

  logic clk = 1'b0;
  logic rst = 1'b1;
  logic retire;

  always #5 clk = ~clk;

  riscv_top #(
    .IMEM_WAIT (IMEM_WAIT),
    .DMEM_WAIT (DMEM_WAIT)
  ) dut (
    .clk    (clk),
    .rst    (rst),
    .retire (retire)
  );

  string hex_file;
  string data_file;
  string console_file;
  int    console_fd = 0;
  bit    trace;
  bit    stats;
  int    max_cycles = 200000;
  int    reset_at   = 0;
  bit    reset_applied = 0;
  int    cycles     = 0;
  int    errors     = 0;

  // ---------------- setup ----------------
  initial begin
    if (!$value$plusargs("HEX=%s", hex_file)) begin
      $display("ERROR: no program given, use +HEX=<file>");
      $finish;
    end
    void'($value$plusargs("MAX_CYCLES=%d", max_cycles));
    void'($value$plusargs("RESET_AT=%d", reset_at));
    trace = $test$plusargs("TRACE");
    stats = $test$plusargs("STATS");

    if ($value$plusargs("CONSOLE=%s", console_file)) begin
      console_fd = $fopen(console_file, "w");
      if (console_fd == 0) begin
        $display("ERROR: cannot open console file %s", console_file);
        $finish;
      end
    end

    if ($test$plusargs("VCD")) begin
      $dumpfile("build/wave.vcd");
      $dumpvars(0, tb_top);
    end

    $readmemh(hex_file, dut.u_imem.mem);
    if ($value$plusargs("DHEX=%s", data_file))
      $readmemh(data_file, dut.u_dmem.mem);

    // self-test of the TOHOST check: an unknown value on one byte enable
    if ($test$plusargs("SELFTEST_BE_X"))
      force dut.dmem_be = 4'b111x;

    // release reset on a falling edge, away from the rising edge the design uses
    repeat (3) @(posedge clk);
    @(negedge clk);
    rst = 1'b0;

    // optional second reset in the middle of the program. The program starts
    // over, so its initial data is loaded again (a reset does not restore
    // memory contents, and some programs expect their initial data).
    // The console output also starts over (only the run after the reset counts).
    if (reset_at > 0) begin
      repeat (reset_at) @(posedge clk);
      @(negedge clk);
      rst = 1'b1;
      reset_applied = 1;
      if (data_file != "")
        $readmemh(data_file, dut.u_dmem.mem);
      if (console_fd != 0) begin
        $fclose(console_fd);
        console_fd = $fopen(console_file, "w");
      end
      repeat (2) @(negedge clk);
      rst = 1'b0;
    end
  end

  // ---------------- cycle accounting ----------------
  // Every cycle is counted in exactly one group, decided at WB:
  //   an instruction finished, the pipeline was frozen, or WB holds an empty
  //   slot (and then the slot's tag says why it is empty).
  int n_instret  = 0;
  int n_fill     = 0;
  int n_lu       = 0;
  int n_br       = 0;
  int n_flush    = 0;
  int n_freeze   = 0;

  int tag_id, tag_ex, tag_mem, tag_wb;   // copy of the pipeline: one tag per stage

  // ---------------- hazard counters (functional coverage) ----------------
  int n_fwd_ex_mem   = 0;  // an operand the EX instruction uses comes from EX/MEM
  int n_fwd_ex_wb    = 0;  // an operand the EX instruction uses comes from MEM/WB
  int n_fwd_id       = 0;  // branch comparator operand taken from EX/MEM
  int n_load_use     = 0;  // load-use stall cycles
  int n_br_stall_ex  = 0;  // branch waiting for an ALU result in EX
  int n_br_stall_mem = 0;  // branch waiting for a load in MEM
  int n_flush_ev     = 0;  // IF.Flush (taken branch / jump)
  int n_imem_wait    = 0;  // cycles waiting for instruction memory
  int n_dmem_wait    = 0;  // cycles waiting for data memory

  // end of the program
  bit          end_in_mem = 0;   // the TOHOST store is in MEM
  bit          end_in_wb  = 0;   // the TOHOST store is in WB
  bit          tohost_bad = 0;   // TOHOST was not written with sw
  logic [31:0] result;

  task clear_run();
    cycles   = 0;
    n_instret = 0; n_fill = 0; n_lu = 0; n_br = 0; n_flush = 0; n_freeze = 0;
    n_fwd_ex_mem = 0; n_fwd_ex_wb = 0; n_fwd_id = 0; n_load_use = 0;
    n_br_stall_ex = 0; n_br_stall_mem = 0; n_flush_ev = 0; n_imem_wait = 0; n_dmem_wait = 0;
    tag_id = T_FILL; tag_ex = T_FILL; tag_mem = T_FILL; tag_wb = T_FILL;
    end_in_mem = 0;
    end_in_wb  = 0;
    tohost_bad = 0;
  endtask

  // Called once per cycle (reset low) from the main block, before the
  // registers update on this clock edge.
  task count_cycle();
    logic pipe_write, uses_rs1, uses_rs2;
    pipe_write = dut.u_core.pipe_write;

    // --- the core must agree with the testbench copy, every cycle ---
    if ((tag_wb == T_REAL) !== (dut.u_core.wb_valid === 1'b1)) begin
      $display("ERROR: valid bit in WB does not match the testbench (cycle %0d)", cycles);
      errors++;
    end
    if (retire !== (pipe_write && tag_wb == T_REAL)) begin
      $display("ERROR: retire is %b, expected %b (cycle %0d)", retire,
               pipe_write && tag_wb == T_REAL, cycles);
      errors++;
    end

    // --- which group this cycle belongs to ---
    // (instructions are counted from the core's own retire output)
    if (retire === 1'b1)
      n_instret++;
    if (!pipe_write) begin
      n_freeze++;
    end else begin
      case (tag_wb)
        T_REAL:     ;
        T_FILL:     n_fill++;
        T_LOAD_USE: n_lu++;
        T_BRANCH:   n_br++;
        default:    n_flush++;
      endcase
    end

    // --- move the tags like the pipeline registers move ---
    if (pipe_write) begin
      tag_wb  = tag_mem;
      tag_mem = tag_ex;
      if (dut.u_core.id_ex_bubble)
        tag_ex = dut.u_core.u_hazard.load_use ? T_LOAD_USE : T_BRANCH;
      else
        tag_ex = tag_id;
    end
    if (dut.u_core.if_id_write)
      tag_id = dut.u_core.if_flush ? T_FLUSH : T_REAL;

    // --- hazard counters ---
    // an operand counts as forwarded only if the instruction in EX really uses
    // it: a valid instruction that writes a register or memory (instructions
    // decoded as nop, such as CSR instructions, do not count)
    uses_rs1 = dut.u_core.ex_valid && (dut.u_core.ex_reg_write || dut.u_core.ex_mem_write) &&
               dut.u_core.ex_alu_src_a == 2'd0 &&
               !dut.u_core.ex_link && dut.u_core.ex_alu_op != 2'b01;
    uses_rs2 = dut.u_core.ex_valid && (dut.u_core.ex_reg_write || dut.u_core.ex_mem_write) &&
               ((!dut.u_core.ex_alu_src && !dut.u_core.ex_link && dut.u_core.ex_alu_op != 2'b01) ||
                dut.u_core.ex_mem_write);
    if (pipe_write) begin
      if ((uses_rs1 && dut.u_core.forward_a == 2'b10) || (uses_rs2 && dut.u_core.forward_b == 2'b10))
        n_fwd_ex_mem++;
      if ((uses_rs1 && dut.u_core.forward_a == 2'b01) || (uses_rs2 && dut.u_core.forward_b == 2'b01))
        n_fwd_ex_wb++;
      if (dut.u_core.id_valid && !dut.u_core.u_hazard.stall &&
          ((dut.u_core.forward_id_a && (dut.u_core.id_branch || dut.u_core.id_jalr)) ||
           (dut.u_core.forward_id_b && dut.u_core.id_branch)))
        n_fwd_id++;
      if (dut.u_core.u_hazard.load_use)        n_load_use++;
      if (dut.u_core.u_hazard.branch_wait_ex)  n_br_stall_ex++;
      if (dut.u_core.u_hazard.branch_wait_mem) n_br_stall_mem++;
      if (dut.u_core.if_flush)                 n_flush_ev++;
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
  logic        fetch_held = 1'b0;   // a finished fetch is kept because IF/ID is held

  always @(posedge clk) begin
    if (rst) begin
      // reset cancels any request that was waiting
      imem_waiting <= 1'b0;
      dmem_waiting <= 1'b0;
      fetch_held   <= 1'b0;

      // nothing may be written or finish while reset is high
      if (dut.dmem_req === 1'b1 || retire === 1'b1) begin
        $display("ERROR: data request or retire while reset is high");
        errors++;
      end
    end else begin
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

      // a kept fetch must not be requested again until IF/ID takes it
      if (fetch_held && dut.imem_req === 1'b1) begin
        $display("ERROR: instruction fetched again while the last one is kept (cycle %0d)", cycles);
        errors++;
      end
      if (dut.u_core.if_id_write)
        fetch_held <= 1'b0;
      else if (dut.imem_req && dut.imem_ready)
        fetch_held <= 1'b1;

      imem_waiting <= dut.imem_req && !dut.imem_ready;
      imem_addr_q  <= dut.imem_addr;
      dmem_waiting <= dut.dmem_req && !dut.dmem_ready;
      dmem_addr_q  <= dut.dmem_addr;
      dmem_we_q    <= dut.dmem_we;
      dmem_be_q    <= dut.dmem_be;
      dmem_wdata_q <= dut.dmem_wdata;
    end
  end

  // ---------------- reporting ----------------
  task print_stats();
    $display("STATS fwd_ex_mem=%0d fwd_ex_wb=%0d fwd_id=%0d load_use=%0d br_stall_ex=%0d br_stall_mem=%0d flush=%0d imem_wait=%0d dmem_wait=%0d",
             n_fwd_ex_mem, n_fwd_ex_wb, n_fwd_id, n_load_use, n_br_stall_ex,
             n_br_stall_mem, n_flush_ev, n_imem_wait, n_dmem_wait);
  endtask

  // CPI with three decimals, using integer math only
  task print_perf();
    int cpi_x1000;
    cpi_x1000 = (n_instret > 0) ? (cycles * 1000) / n_instret : 0;
    $display("PERF cycles=%0d instret=%0d cpi=%0d.%03d fill=%0d load_use=%0d branch_stall=%0d flush=%0d mem_freeze=%0d",
             cycles, n_instret, cpi_x1000 / 1000, cpi_x1000 % 1000,
             n_fill, n_lu, n_br, n_flush, n_freeze);
  endtask

  task finish_run(input string reason);
    if (stats)
      print_stats();
    if (reason == "" && result == 32'd1 && errors == 0)
      $display("PASS  %-44s %6d cycles  (imem wait %0d, dmem wait %0d)",
               hex_file, cycles, IMEM_WAIT, DMEM_WAIT);
    else if (reason != "")
      $display("FAIL  %-44s %s  (imem wait %0d, dmem wait %0d)",
               hex_file, reason, IMEM_WAIT, DMEM_WAIT);
    else if (result == 32'd1)
      $display("FAIL  %-44s %0d checker errors  (imem wait %0d, dmem wait %0d)",
               hex_file, errors, IMEM_WAIT, DMEM_WAIT);
    else
      $display("FAIL  %-44s check %0d failed  (imem wait %0d, dmem wait %0d)",
               hex_file, result >> 1, IMEM_WAIT, DMEM_WAIT);
    print_perf();
    if (reset_at > 0)
      $display("RESET applied=%0d at=%0d", reset_applied, reset_at);
    if (console_fd != 0)
      $fclose(console_fd);
    $finish;
  endtask

  // ---------------- main loop ----------------
  always @(posedge clk) begin
    if (rst) begin
      clear_run();
    end else begin
      cycles++;
      count_cycle();

      // print register writes (only once, not again while the pipeline is frozen)
      if (trace && dut.u_core.pipe_write &&
          dut.u_core.wb_reg_write && dut.u_core.wb_rd != 5'd0)
        $display("%6d  x%-2d <= %08h", cycles, dut.u_core.wb_rd, dut.u_core.wb_data);

      // the TOHOST store leaves WB: the program is finished
      if (end_in_wb && retire)
        finish_run(tohost_bad ? "TOHOST was not written with sw" : "");

      // the TOHOST store moves from MEM to WB
      if (end_in_mem && dut.u_core.pipe_write) begin
        end_in_mem = 0;
        end_in_wb  = 1;
      end

      if (dut.dmem_req && dut.dmem_we && dut.dmem_ready) begin
        // simulation console: print one character
        if (dut.dmem_addr == CONSOLE) begin
          if (dut.dmem_be[0] !== 1'b1) begin
            $display("ERROR: console write without byte 0 (be=%b, cycle %0d)", dut.dmem_be, cycles);
            errors++;
          end else if (console_fd != 0) begin
            $fwrite(console_fd, "%c", dut.dmem_wdata[7:0]);
          end else begin
            $write("%c", dut.dmem_wdata[7:0]);
            $fflush;
          end
        end

        // TOHOST: remember the result, finish when this store retires
        if (dut.dmem_addr == TOHOST) begin
          if (dut.dmem_be !== 4'b1111) begin
            $display("ERROR: TOHOST must be written with sw (be=%b, cycle %0d)", dut.dmem_be, cycles);
            errors++;
            tohost_bad = 1;
          end
          if (end_in_mem || end_in_wb) begin
            $display("ERROR: TOHOST written twice (cycle %0d)", cycles);
            errors++;
          end
          result = dut.dmem_wdata;
          if (dut.u_core.pipe_write)
            end_in_wb = 1;
          else
            end_in_mem = 1;
        end
      end

      if (cycles >= max_cycles)
        finish_run($sformatf("timeout after %0d cycles", cycles));
    end
  end

endmodule
