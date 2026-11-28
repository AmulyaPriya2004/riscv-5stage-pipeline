# Verification

Testing is done at two levels: every RTL module on its own (unit tests), then the whole core
running programs. On top of that, bugs were put into the RTL on purpose to check that the tests
catch them.

![Verification flow](images/verification_flow.svg)

## Quick start

```sh
make            # unit tests + all programs (no wait states and imem 2 / dmem 3)
make regress    # lint + unit + all programs with 6 wait-state settings (408 runs) + reset + negative tests
```

| Command | What it runs |
|---------|--------------|
| `make unit`       | the 11 unit testbenches |
| `make directed`   | hand-written programs |
| `make compliance` | official riscv-tests rv32ui |
| `make random`     | random programs |
| `make c`          | C programs (Hello World and `c_test`), output compared with `.expected` files |
| `make test`       | all three program suites with the settings in `CONFIGS` (default `0_0 2_3`) |
| `make sweep`      | all programs with wait states `0_0 1_0 0_1 1_1 2_3 3_1` (imem_dmem) |
| `make reset-test` | directed and compliance programs, reset again after 3, 7, 13, 29, 41 or 97 cycles |
| `make negative`   | programs that must FAIL: checks that the test flow catches bad results |
| `make lint`       | `verilator --lint-only -Wall` on the RTL |
| `make verilator`  | all programs on Verilator builds (second simulator) |
| `make run PROG=<hex>`  | one program, prints every register write and the hazard counters |
| `make wave PROG=<hex>` | one program, writes `build/wave.vcd` |

Only Icarus Verilog (11 or newer) and Python 3 are needed. All programs are already built in the
`hex/` folders. A RISC-V GCC is only needed to rebuild them (`make hex`, `make compliance-hex`,
`make random-hex`).

## 1. Unit testbenches (`tb/unit/`)

Each testbench prints `PASS <name> (<n> checks)` or the failing cases and `FAIL`.

| Testbench | What it checks | Checks |
|-----------|----------------|-------:|
| `tb_alu`             | corner cases (overflow, shift amounts, signed/unsigned compare) and 2,000 random operand pairs for every operation against a reference model | 20,024 |
| `tb_alu_control`     | every ALUOp x funct3 x funct7[5] combination | 64 |
| `tb_control`         | control signals for every opcode; all unsupported opcodes must be a nop | 132 |
| `tb_imm_gen`         | encodes I/S/B/U/J instructions with known immediates (edge and random) and checks they come back; real assembler encodings | 8,086 |
| `tb_branch_unit`     | all branch types on every pair of edge values, plus random | 3,520 |
| `tb_forwarding_unit` | each forwarding case (priority, x0, RegWrite = 0, ID forwarding), plus random against a model | 5,014 |
| `tb_hazard_unit`     | every stall / flush / freeze case and their priority, plus 10,000 random inputs against a model | 10,025 |
| `tb_load_store_unit` | every load and store type at every offset, checked byte by byte | 8,082 |
| `tb_regfile`         | reset, all 32 registers on both ports, x0, write enable, same-cycle bypass | 103 |
| `tb_pipeline_regs`   | PC and the four pipeline registers: reset, load, hold, flush, bubble, valid bits, every data bit (all ones / all zeros) | 42 |
| `tb_memory`          | ready timing with 0, 2, 3 and 256 wait states, counter restart, garbage read data outside the ready cycle, byte enables, no write before ready | 26 |

## 2. Programs on the whole core

### Test suites

| Suite | Folder | Programs | What it covers |
|-------|--------|---------:|----------------|
| Directed   | `tests/directed`    | 8  | written to hit each hazard on purpose |
| Compliance | `tests/riscv-tests` | 38 | official rv32ui tests: every instruction with many values and dependency distances |
| Random     | `tests/random`      | 20 | 250 random instructions each, dense dependencies, every register and data word checked |
| C          | `tests/c`           | 2  | real C compiled with GCC: Hello World and a 25-check C feature test, printed output checked |

**Directed tests**

| Test | What it checks |
|------|----------------|
| `alu_test`           | every ALU instruction, `lui`, `auipc`, writes to `x0` |
| `forward_test`       | EX/MEM and MEM/WB forwarding, priority, `x0`, store data, register file bypass |
| `load_use_test`      | load followed by use as rs1, rs2, address, store data, branch and `jalr` operand |
| `branch_test`        | all branches taken and not taken, flushing, loops, `jal`, `jalr` (incl. bit 0 clear), calls |
| `branch_hazard_test` | branch / `jalr` operands from the previous ALU op or load, forwarding into ID, IF.Flush |
| `mem_test`           | byte / half / word loads and stores at every offset, sign extension |
| `fib_test`           | recursive Fibonacci using the stack |
| `sort_test`          | bubble sort |

**Compliance tests** come from the official
[riscv-tests](https://github.com/riscv-software-src/riscv-tests) (`isa/rv32ui`). They normally need
CSRs and `ecall`, so `tests/riscv-tests/env/riscv_test.h` replaces the standard environment and
reports pass / fail by a store to TOHOST. `fence_i` is left out because it needs self-modifying
code. Tests with a `.data` section also get a `.data.hex` file for the data memory.

**Random tests** are made by `scripts/gen_random_test.py`. It fills registers and a 16-word data
area with random values, then writes 250 random ALU / load / store / branch / `jal` instructions.
Source registers are often the ones written just before, so the program is full of hazards. The
script runs every instruction through its own small RV32I model and finishes the program with a
`CHECK` of every register and every data word.

**C programs** are compiled with GCC (`-O2`) together with a small startup file (`crt0.S`) and a
`printf` that writes to the console address `0x0FF8`. `hello` prints Hello World. `c_test` checks
multiply / divide through `libgcc`, recursion, sorting, `.bss`, strings, structs, pointers,
`char` / `short` types, indirect calls through a function-pointer table, a `switch` jump table and
shifts, and returns the number of failed checks. The inputs of the function-pointer and `switch`
checks come from `volatile` variables, so the compiler cannot work them out in advance; the
disassembly shows the indirect calls (`jalr a5`) and the jump through the table (`lw` from
`.rodata`, then `jr a5`). The runner compares the printed text with `tests/c/<name>.expected`
byte for byte, so a missing, extra, doubled or reordered character fails the test. See
[simulation_and_implementation.md](simulation_and_implementation.md#6-run-a-c-program-hello-world).

### How a program reports its result

Every program ends with a store to `0xFFC` (TOHOST): 1 means pass, `(n << 1) | 1` means check
number `n` failed. The macros are in `tests/directed/macros.h`:

```asm
#include "macros.h"

TEST_START
    li   a0, 2
    li   a1, 3
    add  a2, a0, a1
    CHECK(1, a2, 5)        // check number 1: a2 must be 5
TEST_END
```

`CHECK` uses `gp`, `t5` and `t6`, so tests should not keep values in them.

### The system testbench (`tb/tb_top.sv`)

| Plusarg | Meaning |
|---------|---------|
| `+HEX=<file>` | program for the instruction memory |
| `+DHEX=<file>` | initial data memory (optional) |
| `+CONSOLE=<file>` | console output to a file instead of the screen (the runner always uses this) |
| `+RESET_AT=<n>` | reset the core again after `n` cycles; the program starts over |
| `+TRACE` | print every register write |
| `+STATS` | print the hazard counters at the end |
| `+VCD` | write `build/wave.vcd` |
| `+MAX_CYCLES=<n>` | timeout (default 200,000) |

While a program runs, `tb_top` also checks:

- **memory protocol**: a request that was waiting in the last cycle must still be there, with the
  same address (and data / byte enables for writes). A reset cancels waiting requests.
- **x0**: register 0 must stay zero
- **TOHOST and console writes**: TOHOST must be written with `sw` (all 4 byte enables), a console
  character needs byte enable 0
- **reset**: while reset is high there is no data request and no `retire` pulse
- **valid bits**: the core's valid bit in WB must match the testbench's own copy of the pipeline

A program that passes its own checks but triggers one of these is reported as `FAIL`.

### When does a run pass?

The runner (`scripts/run_tests.py`) only counts a run as passed if:

1. the simulator exits normally,
2. its output has **exactly one** result line, and it starts with `PASS`,
3. the console output, which goes to its own file so a program cannot print a fake result line,
   is **byte for byte** the expected file (or empty if the program has no `.expected` file).

`tests/negative/` has programs that break each rule on purpose: one prints a line starting with
`PASS` and then fails, one prints the wrong text, one prints an extra line, one writes TOHOST with
`sb`, and one never ends. `make negative` checks that all of them fail.

### Reset in the middle of a program

`make reset-test` runs the directed and compliance programs again with a reset after 3, 7, 13,
29, 41 or 97 cycles (552 runs). The testbench reloads the program's initial data, the program
starts over and must still pass, and the reset checker must stay quiet. Across a wider sweep of
reset points, resets hit the core while a load or store was waiting for memory and while one was
completing in that very cycle; none of these accesses happened.

### Read data only in the ready cycle

The memory models return the garbage value `0xBADBAD00` in every cycle except the ready cycle, as
the interface allows. So every program run also checks that the core only takes read data when
`ready` is high, including a load that finishes while the pipeline is frozen.

### Performance counters

`tb_top` also prints a `PERF` line with cycles, finished instructions (from the core's `retire`
output), CPI and the lost cycles per group. `make perf` only writes its report if every run
passed and every program finishes the same number of instructions under all 16 wait-state
settings. See [performance.md](performance.md) for how the counters are checked.

### Hazard coverage

`tb_top` counts how often each hazard mechanism is used, and `scripts/run_tests.py` adds the
counts up over all runs and warns if one is zero. Result of `make regress`:

```
Hazard coverage (summed over all runs):
  forward EX/MEM -> EX                    30228
  forward MEM/WB -> EX                    19122
  forward EX/MEM -> ID (branch)           34050
  load-use stall                           7974
  branch stall, ALU result in EX          21414
  branch stall, load in MEM                8370
  IF.Flush (taken branch / jump)          38508
  instruction memory wait cycles         387212
  data memory wait cycles                 47796

All 408 runs passed.
```

### Second simulator

A forwarding event is only counted if the instruction in EX really uses that operand (a valid
instruction that reads `rs1` / `rs2`, including store data), so instructions that only have the
register number in their immediate bits are not counted.

`make verilator` builds the same `tb_top` with Verilator and runs all programs on it. All 136
runs pass, and every program gives exactly the same cycle count, instruction count and hazard
counters on Verilator and on Icarus (checked for all 68 programs with 0/0 and 2/3 wait states).
Two independent simulators agreeing on every number makes simulator-specific behavior very unlikely.

## 3. Checking the tests themselves (mutation check)

Passing tests only mean something if they would fail on a broken design. 19 different bugs were
put into a copy of the RTL, one at a time. For each one the unit testbenches, all program suites
(0/0 and 2/3 wait states, plus 1/0 and 3/1 where noted) and the reset test were run. Every bug was
caught:

| Bug put in | Caught by |
|------------|-----------|
| 1. no EX/MEM -> EX forwarding (rs2)      | unit, programs, reset test |
| 2. no MEM/WB -> EX forwarding (rs1)      | unit, programs, reset test |
| 3. no EX/MEM -> ID forwarding (rs2)      | unit, programs, reset test |
| 4. no load-use stall                     | unit, programs, reset test |
| 5. no branch stall for ALU result in EX  | unit, programs, reset test |
| 6. no branch stall for load in MEM       | unit, programs, reset test |
| 7. no IF.Flush                           | unit, programs, reset test |
| 8. data memory wait states ignored       | unit, programs (with wait states), protocol checker |
| 9. `sra` behaves like `srl`              | unit, programs, reset test |
| 10. `lh` not sign extended               | unit, programs, reset test |
| 11. `jalr` does not clear bit 0          | programs (`branch_test` check 21) |
| 12. no register file bypass              | unit, programs, reset test |
| 13. finished store sent again during a freeze | programs with 1/0 and 3/1 (every program: TOHOST written twice, C output doubled) |
| 14. load data not kept during a freeze   | programs with 1/0 and 3/1 (garbage read data) |
| 15. kept instruction fetch ignored       | programs, reset test |
| 16. data request during reset            | reset test (reset checker) |
| 17. `retire` pulse during reset          | reset test (reset checker) |
| 18. flush leaves the valid bit set       | unit, programs (valid-bit check), reset test |
| 19. bit 31 lost in EX/MEM                | unit, programs, reset test |

Things worth noting:

- Bugs 13 and 14 only show when the data memory finishes while the instruction memory is still
  waiting, which needs a slower instruction memory (1/0, 3/1). Both settings are part of
  `make sweep`. Before the memory models returned garbage outside the ready cycle, bug 14 was not
  caught by any test.
- Bugs 16 and 17 are only visible with a reset in the middle of a program, which is why
  `make reset-test` is part of `make regress`.
- The first version of the tests missed the `jalr` bit-0 bug. The instruction memory ignores the
  low address bits, so an odd PC still fetches the right instruction. `branch_test` now reads the
  PC with `auipc` after such a jump and compares it with an absolute address (`la` would not work,
  because it is PC-relative too).

## 4. Problems found by the tests

| Found by | Problem | Fix |
|----------|---------|-----|
| `tb_alu_control` | `instr[30]` was used for every R-type funct3, so some reserved encodings gave a wrong ALU operation | only use it for `sub` / `sra` |
| mutation check | no test noticed a `jalr` that keeps bit 0 | new check 21 in `branch_test` |
| mutation check | protocol checker messages were hidden by the test's own FAIL line | `run_tests.py` now reports checker errors |
| C Hello World | with wait states every character was printed up to 3 times: a data store that finished while the pipeline was frozen was sent again | `dmem_done` in the MEM stage (see [memory_interface.md](memory_interface.md)) |
| independent review | a program could print a fake `PASS` line; the output check ignored order and extra lines; TOHOST passed with no bytes written; `make perf` hid failures | console in its own file, exact compare, one result line, byte-enable checks, `make perf` stops on failure; `tests/negative/` checks all of these |
| independent review | the instruction count stopped when the final store reached MEM, so it depended on the memory timing | the run ends when the store leaves WB; `make perf` checks the count is the same for all settings |
| independent review | `tb_pipeline_regs` compared only 64 bits; `c_test`'s function-pointer and `switch` checks were computed by the compiler; the memory models kept read data valid after `ready`; `WAIT_STATES` >= 256 wrapped to 0; the protocol checker was not reset | 128-bit compare + all-ones values; `volatile` inputs, checked in the disassembly; garbage outside `ready`; full-width counter; checker reset + `make reset-test` |
| independent review | a store and a `retire` pulse could still happen on the reset edge; a finished fetch was thrown away and fetched again while the data memory waited | no data request / retire while reset is high; `fetch_done` keeps the fetched instruction |

## Adding tests

- **Negative**: a program that must fail goes into `tests/negative/` (add it to `NEG_C` or
  `NEG_ASM` in the Makefile and run `make negative-hex negative`).

- **C**: add `tests/c/my_prog.c`, add `my_prog` to `C_PROGS`, run `make c-hex c`. Optionally save
  its output as `tests/c/my_prog.expected`.

- **Directed**: add `tests/directed/my_test.S`, add `my_test` to `DIRECTED` in the Makefile, run
  `make hex directed`.
- **Random**: `make random-hex SEEDS="21 22 23"` writes `tests/random/random_21.S` etc. and builds them.
- **Unit**: add `tb/unit/tb_<name>.sv` with a module of the same name that prints `PASS` / `FAIL`,
  and add it to `UNIT_TESTS` in the Makefile.
