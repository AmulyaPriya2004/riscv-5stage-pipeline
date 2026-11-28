# Development log

What was built, in the order it was done, and why. Newest at the bottom.

## Step 1: first working pipeline

**Goal:** a five-stage RV32I pipeline in simple SystemVerilog, one file per module, following
*Computer Organization and Design, RISC-V Edition* (Patterson & Hennessy), ready for GitHub.

**Decisions**

| Topic | Choice | Reason |
|-------|--------|--------|
| Instruction set | 37 RV32I instructions; `fence`, `ecall`, `ebreak`, CSRs decode as nop | the whole user-level integer set without the system part, which needs traps / CSRs |
| Branches | resolved in EX, fetch continues at `pc + 4`, 2-cycle flush when taken | simplest correct version to start with |
| Memories | separate instruction / data ports, req/ready handshake, `WAIT_STATES` parameter | needed for "request/response timing and wait-state handling" |
| Waiting | freeze the whole pipeline while a memory is not ready | simple and always correct |
| Register file | write on the clock edge + pass-through to the read ports | same effect as the book's "write first half, read second half" |
| Simulator | Icarus Verilog 12, Verilator 5 for lint | free and installed |
| Test end | store to TOHOST `0xFFC`, value 1 = pass, `(n << 1) \| 1` = check n failed | same idea as riscv-tests |

**Built:** `alu`, `regfile`, `imm_gen`, `decoder` (single decoder), `branch_unit`,
`forwarding_unit`, `hazard_unit`, `load_store_unit`, `riscv_core` (pipeline registers inside),
memory models, `riscv_top`, `tb_top`, `tb_alu`, `tb_regfile`, and 7 assembly tests.

**Problems and fixes**

- `fib_test` with fib(15) took about 33,000 cycles with no wait states and timed out with wait
  states. Changed to fib(12).
- Icarus printed `sorry: constant selects in always_* processes are not currently supported` for
  `load_store_unit` and `imm_gen`. Rewrote those parts with `assign` statements (also easier to read).
- Verilator `-Wall` warned about unused address bits in the memories and unused instruction bits in
  the decoder. Added `lint_off` comments around exactly those signals.

**Result:** all tests passed with 0 and 2/3 wait states. Turning off forwarding, the load-use stall,
the branch flush or the register file bypass made the related tests fail.

## Step 2: matching the book's final datapath (Figure 4.62)

**Goal:** make the architecture look like the book's final datapath.

**Decisions** (asked and agreed)

| Question | Answer |
|----------|--------|
| Separate files for the pipeline registers? | yes: `if_id_reg`, `id_ex_reg`, `ex_mem_reg`, `mem_wb_reg` (+ `pc_reg`) |
| Control style | book style: `control` (main control, ALUOp) + `alu_control` |

**Changes**

- Branch comparator and target adder moved from EX to ID. A taken branch now costs 1 cycle.
- IF.Flush only clears IF/ID.
- The hazard unit got two new stall cases for branches whose operands are not ready
  (ALU result in EX: 1 stall, load: 2 stalls). The book describes them in the text.
- The forwarding unit got ID forwarding (EX/MEM -> comparator).
- The "0" mux in front of ID/EX became the `bubble` input of `id_ex_reg`.
- `decoder.sv` was replaced by `control.sv` + `alu_control.sv`.
- `riscv_core.sv` now only connects the blocks, with stage prefixes on every signal.
- New test `branch_hazard_test`.

**Result:** all tests passed. Simple tests got a little slower (`alu_test` 141 -> 167 cycles,
because every `CHECK` is a branch right after a `li`), branch-heavy code got faster
(`fib_test` 9975 -> 9333 cycles). Turning off EX forwarding, ID forwarding, the load-use stall,
either branch stall or IF.Flush made tests fail.

## Step 3: full verification

**Goal:** test everything, at every level.

**Changes**

- Folders: `tb/unit/` for unit testbenches, `tests/directed/`, `tests/riscv-tests/`, `tests/random/`.
- 11 unit testbenches, one per RTL module (about 55,000 checks).
- 38 official rv32ui compliance tests with our own `riscv_test.h` (no CSRs / ecall). `fence_i` left
  out. Shared linker script: code at `0x0`, data at `0x2000`.
- Random test generator with its own RV32I model, 20 seeds.
- `tb_top`: data memory loading (`+DHEX`), memory protocol checker, x0 checker, hazard counters
  (`+STATS`), timeout plusarg.
- `scripts/run_tests.py`: runs every program on several simulator builds in parallel, prints a
  summary per suite and the summed hazard coverage.
- Makefile targets: `unit`, `directed`, `compliance`, `random`, `test`, `sweep` (6 wait-state
  settings), `regress`.

**Problems and fixes**

- Icarus does not support assigning a whole array with `'{...}`. Filled those arrays element by
  element.
- `tb_alu_control` found a real RTL problem: `instr[30]` was used for every R-type funct3, so
  reserved encodings got a wrong ALU operation. `alu_control` now only uses it for `sub` / `sra`.
- The runner's `--sims` option swallowed the test folders. Changed to a repeatable `--sim`.
- Mutation check: a `jalr` that keeps bit 0 was not caught by any test, because the instruction
  memory ignores the low address bits. Added check 21 to `branch_test` (`auipc` compared with an
  absolute address, since `la` is PC-relative and would be wrong in the same way).
- Checker messages were hidden behind the program's FAIL line. The runner now adds
  `[n checker errors]` to the result.

**Result:** `make regress`: lint clean, 11/11 unit testbenches, 396/396 program runs. All 12 injected
bugs were caught.

## Step 4: documentation

**Goal:** document everything, with colored block diagrams.

- `docs/` with pages for the architecture, hazards, memory interface, verification and this log.
- Diagrams are SVG files drawn by `docs/diagrams/make_diagrams.py`, one color per pipeline stage
  (IF green, ID gray, EX blue, MEM yellow, WB red), so they can be changed together with the design.

## Step 5: simulation / implementation guide, synthesis, second simulator

**Goal:** explain how to simulate and implement the core, and check the "implement" part for real.

- New guide `docs/simulation_and_implementation.md`: tools, running tests, waveforms, writing a
  program, debugging a failure, Verilator, synthesis, FPGA steps.
- Synthesis with Yosys (`make synth`, `make synth-xilinx`, using `yowasp-yosys`). The normal Yosys
  reader rejects `import riscv_pkg::*;` inside a module (and in the module header too), so the flow
  uses the slang frontend (`read_slang --threads 1`). No RTL change was needed. Result: no latches,
  `check -assert` passes, about 2,270 LUTs and 1,432 flip-flops on Xilinx 7-series.
- Verilator as a second simulator (`make verilator`). The runner now runs both Icarus and Verilator
  builds. All 132 runs pass with exactly the same cycle counts as Icarus.
- `tb_top` releases reset with a blocking assignment on a falling edge (Verilator warned about a
  non-blocking assignment in an `initial` block). Cycle counts did not change.
- Testing the guide found a wrong command: `rtl/*.sv` compiles in alphabetical order, before the
  package. Added `rtl/files.f` with the compile order; the Makefile, Icarus (`-c`) and Verilator
  (`-f`) all use it.
- The default `RISCV_TESTS` path in the Makefile pointed to a folder on the development machine. It
  is now `riscv-tests` (a clone next to the Makefile), as described in `tests/riscv-tests/README.md`.

## Step 6: C programs and Hello World

**Goal:** run a real C program on the core and print Hello World.

- `tests/c/`: `crt0.S` (stack, `.bss`, call `main`, report the result), `console.c` (`putchar`,
  `puts`, a small `printf`, `memset`, `memcpy`), a linker script that puts constants in the data
  memory, `hello.c` and `c_test.c` (25 checks of compiler-generated code). Multiply and divide come
  from `libgcc`.
- `tb_top`: a store to `0x0FF8` (CONSOLE) prints a character.
- The runner compares the printed output with `tests/c/<name>.expected`.
- New targets: `make hello`, `make c`, `make c-hex`. The C programs are part of `make test`,
  `make sweep` and `make verilator`.

**Problem found:** with wait states, Hello World printed every character up to three times. When
the data store finished while the instruction memory was still waiting, the frozen pipeline sent
the same store again. This was listed as a known limitation; the console was the first device where
it mattered. **Fix:** `dmem_done` and `dmem_rdata_q` in the MEM stage of `riscv_core.sv` remember a
finished data access during a freeze. The C programs fail with the old behavior and pass with the
fix. Cost: 33 flip-flops, about 50 LUTs.

**Result:** lint clean, 11/11 unit testbenches, 408/408 runs (68 programs x 6 wait-state settings),
136/136 on Verilator with the same cycle counts as Icarus.

## Step 7: CPI counter and performance analysis

**Goal:** measure the CPI and explain where the cycles go.

- A `valid` bit in every pipeline register (0 for bubbles and flushed instructions) and a new
  core output `retire` (one pulse per finished instruction, like `minstret`).
- `tb_top` puts every cycle into one group (instruction, load-use, branch stall, flush, memory
  freeze) and prints a `PERF` line. All counting is now done in one `always` block, so Icarus and
  Verilator give exactly the same numbers (before, the hazard counters could differ by one in the
  last cycle).
- `run_tests.py --csv`, `scripts/perf_report.py`, and `make perf` (68 programs x 16 wait-state
  settings = 1,088 runs) with tables and two charts.
- Checks of the measurement: `cycles = instructions + lost cycles + 3` holds for every run
  (*corrected in step 9: this constant only held because every program ends with `j .`, and the
  instruction count depended on the memory timing*);
  the instruction count of `alu_test` matches its disassembly; the estimate for branches in EX
  matches the two cycle counts measured with the old EX version (step 2) to within 1 cycle.

**Findings** (details in `docs/performance.md`): CPI 1.16-1.53 without wait states; flushes from
taken branches and calls cost the most in C code; deciding branches in ID saves 7-10 % for C code
(*corrected in step 9: an estimate, 8.7 % for `c_test`, 0 % for `hello`; `fib_test` is assembly*)
but costs 3.5-5.5 % for the test programs; instruction memory wait states multiply the CPI by
(N + 1), while data memory wait states add little and are hidden when both memories are slow.

## Step 8: instruction set reference

- `docs/instruction_set.md`: every supported instruction with format, opcode / funct3 / funct7,
  operation, cycle count and the tests that check it, plus the instruction formats, how decoding
  works, unsupported instructions and pseudo-instructions. All 37 encodings were checked against
  the GNU assembler.
- Checked in simulation what unsupported instructions do: `fence`, `fence.i`, `ecall`, CSR
  instructions do nothing, but M-extension instructions are not detected (`mul` runs as `add`),
  which is now documented.
- The branch handling stays as it is (fetch `pc + 4`, decide branches in ID); the ideas for
  changing it were removed from the docs.

## Step 9: fixes after an independent review

An independent review (a fresh Claude Code session, asked to find errors without changing
anything) reproduced all results, found no wrong result for any supported instruction, but found
real weaknesses in how results were judged and measured. All of them were reproduced first, then
fixed:

**Test flow could accept a failed program**
- A program could print a line starting with `PASS` and the runner believed it. Now the console
  goes to its own file, the runner needs exactly one result line from the testbench and a normal
  simulator exit.
- The expected-output check ignored line order and extra lines. Now it compares byte for byte.
- TOHOST passed even when no byte was written. Now TOHOST needs `sw` (all byte enables) and a
  console character needs byte 0.
- `make perf` hid failures (`| tail -1`) and put failed runs into the tables. Now it stops, and
  `perf_report.py` refuses data with failed, missing or duplicate runs.
- New `tests/negative/`: 5 programs that must fail (fake PASS, wrong output, extra output, TOHOST
  with `sb`, never ends); `make negative`.

**CPI measurement**
- The run ended when the final store reached MEM, so `alu_test` counted 137 instructions without
  wait states and 136 with one. Now the run ends when the store leaves WB (138, the same for all
  16 settings, and `perf_report.py` checks this for every program).
- Lost cycles are now attributed at WB with a testbench copy of the pipeline, which is checked
  against the core's valid bits every cycle. The old "+ 3 proves the counters" claim is gone.
- The branch-in-EX estimate now matches both old measurements exactly (142 and 9,976).

**Tests that checked less than claimed**
- `tb_pipeline_regs` compared only 64 bits (a broken bit 31 passed). Now 128 bits, plus all-ones
  and all-zeros values.
- `c_test`'s function-pointer and `switch` checks were computed by the compiler. Now their inputs
  are `volatile`; the disassembly shows `jalr a5` (indirect calls) and `jr a5` (jump table).
- The memory models kept read data valid after `ready`, so the saved-load-data logic was never
  tested. Now they return `0xBADBAD00` outside the ready cycle.
- `WAIT_STATES` of 256 or more wrapped to 0. Now the counter is a full integer (tested at 256).
- The protocol checker was not reset. Now it is, and `make reset-test` resets the core in the
  middle of programs (552 runs; resets hit waiting and completing loads and stores).

**Design changes**
- Reset: no data request and no `retire` pulse while reset is high (checked by the testbench).
- `fetch_done`: a fetch that finishes while IF/ID is held is kept instead of fetched again
  (8.5-13 % fewer cycles for `fib_test` with instruction wait states). 33 more flip-flops.
- Kept the book's simple load-use rule (it also stalls for the `rs2` field of instructions that
  have an immediate there), but the coverage counters now only count operands that are really used.

**Mutation check** extended from 13 to 19 injected bugs (reset, fetch buffer, valid bit, a lost
bit 31, kept load data); all caught.

**Docs**: corrected the CPI range wording, the ID-vs-EX claim (estimate, with both percentages),
the check counts, the port count (172), the `control.sv` comment and the `funct7[5]` wording.

**Result:** lint clean; 11/11 unit testbenches; 408/408 program runs; 552/552 reset runs; 10/10
negative runs failed as expected; 136/136 on Verilator with identical numbers; 1,088 performance
runs with all checks passing.

## Step 10: fixes after the second review

A second independent review (fresh session, same instructions) checked the step 9 fixes. With its
own RISC-V model and randomly changing memory timing it compared 97,524 finished instructions and
found **no wrong result** and no wrong-PC fetch, lost load or repeated store. It trusted the CPI
tables. It found more ways the test flow could give false confidence; all were reproduced first:

| Problem | Fix |
|---------|-----|
| The instruction count came from the testbench's own copy of the pipeline, so a broken `retire` output (no pulse for register writes) passed everything, with an identical CSV | `retire` is checked every cycle against the copy, the count comes from real `retire` pulses, the valid bit is also checked while frozen |
| A simulator error message (a data file that cannot be opened) did not fail a run | any error message fails the run; program files must exist |
| `perf_report.py` noticed a missing row, but not a whole missing program or wait-state setting | it checks against the full list: every program in the test folders x every setting; suite labels count the real programs |
| An unknown (X) byte enable on the TOHOST store passed (`!=` instead of `!==`) | four-state checks; `+SELFTEST_BE_X` self-test in `make negative` |
| `/bin/false` as the simulator made all negative tests "fail as expected" | each negative test has a `.reason` file and must fail for that reason after a real simulator run |
| Losing the fetch buffer completely went unnoticed (only slower) | the testbench checks that a kept fetch is not requested again |
| 18 of the 552 reset runs ended before the reset | `RESET applied=0/1` line; such runs are reported as SKIP; C programs added: 576 runs, 558 with a reset |
| After a reset in the middle, the console file kept the output from before | the console output restarts at the reset |
| An old `.data.hex` could survive a rebuild of a program without data | the build removes it |
| `make unit` ignored a fatal error after `PASS`; `make run` exited 0 on FAIL | the real exit status and exactly one PASS line are required |
| `100000u / 7u` and the struct checks in `c_test` were computed by the compiler | `volatile` operands and a global struct array reached through a run-time index (checked in the disassembly) |
| The forwarding counter counted instructions decoded as nop (CSR) | only instructions that write a register or memory count |

Docs: the instruction count source, Hello World's 455 cycles, `.expected` files are required for
printing programs, the random tests (250 choices, 300-331 instructions, registers except `gp`,
`t5`, `t6`), aligned offsets, four program suites in `make test`, `retire` in the `riscv_top` port
list, and `fib_test` called assembly, not compiled C.

Mutation check: two more bugs (no `retire` for register writes, fetch buffer never used), so
21 in total; all caught. The RTL did not change in this step (synthesis is the same).

**Result:** lint clean; 11/11 unit testbenches; 408/408 program runs; 558/558 reset runs with the
reset applied (+18 skipped); all negative tests fail for their expected reason; 136/136 on
Verilator; 1,088 performance runs with all checks passing.

## Ideas for later

- Exceptions and a few CSRs (`mcause`, `mepc`, `mtvec`) to run the standard riscv-tests environment.
- Synchronous-read memories for FPGA block RAM, and an FPGA build.
- The M extension (multiply / divide).
