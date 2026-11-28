# Verification

Testing is done at two levels: every RTL module on its own (unit tests), then the whole core
running programs. On top of that, bugs were put into the RTL on purpose to check that the tests
catch them.

![Verification flow](images/verification_flow.svg)

## Quick start

```sh
make            # unit tests + all programs (no wait states and imem 2 / dmem 3)
make regress    # lint + unit tests + all programs with 6 wait-state settings (408 runs)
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
| `tb_pipeline_regs`   | PC and the four pipeline registers: reset, load, hold, flush, bubble | 26 |
| `tb_memory`          | ready timing with 0, 2 and 3 wait states, counter restart, byte enables, no write before ready | 22 |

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
`char` / `short` types, function pointers, a `switch` jump table and shifts, and returns the number
of failed checks. The runner also compares the printed text with `tests/c/<name>.expected`, line by
line, so a character printed twice or not at all fails the test. See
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
| `+TRACE` | print every register write |
| `+STATS` | print the hazard counters at the end |
| `+VCD` | write `build/wave.vcd` |
| `+MAX_CYCLES=<n>` | timeout (default 200,000) |

While a program runs, `tb_top` also checks:

- **memory protocol**: a request that was waiting in the last cycle must still be there, with the
  same address (and data / byte enables for writes)
- **x0**: register 0 must stay zero

A program that passes its own checks but triggers one of these is reported as `FAIL`.

### Performance counters

`tb_top` also prints a `PERF` line with cycles, finished instructions (from the core's `retire`
output), CPI and the lost cycles per group. The groups add up exactly:
`cycles = instructions + lost cycles + 3` for all 1,088 runs of `make perf`, which checks the
counters themselves. See [performance.md](performance.md).

### Hazard coverage

`tb_top` counts how often each hazard mechanism is used, and `scripts/run_tests.py` adds the
counts up over all runs and warns if one is zero. Result of `make regress`:

```
Hazard coverage (summed over all runs):
  forward EX/MEM -> EX                    58068
  forward MEM/WB -> EX                    68370
  forward EX/MEM -> ID (branch)           33864
  load-use stall                           7926
  branch stall, ALU result in EX          21246
  branch stall, load in MEM                8316
  IF.Flush (taken branch / jump)          37752
  instruction memory wait cycles         440346
  data memory wait cycles                 47586

All 408 runs passed.
```

### Second simulator

`make verilator` builds the same `tb_top` with Verilator and runs all programs on it. All 136
runs pass, and every program gives exactly the same cycle count, instruction count and hazard
counters on Verilator and on Icarus (checked for all 68 programs with 0/0 and 2/3 wait states).
Two independent simulators agreeing on every number makes simulator-specific behavior very unlikely.

## 3. Checking the tests themselves (mutation check)

Passing tests only mean something if they would fail on a broken design. 12 different bugs were
put into a copy of the RTL, one at a time, and all program suites were run (with 0/0 and 2/3 wait
states). Every bug was caught by at least one suite:

| Bug put in | Caught by |
|------------|-----------|
| no EX/MEM -> EX forwarding (rs2)      | directed, compliance, random |
| no MEM/WB -> EX forwarding (rs1)      | directed, compliance, random |
| no EX/MEM -> ID forwarding (rs2)      | directed, compliance, random |
| no load-use stall                     | directed, compliance, random |
| no branch stall for ALU result in EX  | directed, compliance, random |
| no branch stall for load in MEM       | directed, random |
| no IF.Flush                           | directed, compliance, random |
| data memory wait states ignored       | all suites (with wait states) + protocol checker |
| `sra` behaves like `srl`              | directed, compliance, random |
| `lh` not sign extended                | directed, compliance, random |
| `jalr` does not clear bit 0           | directed (`branch_test` check 21) |
| no register file bypass               | directed, compliance, random |
| finished store sent again during a freeze (the old behavior) | C programs only (doubled characters), with wait states |

Two things are worth noting:

- The official compliance tests alone do not catch the missing branch stall after a load. That is
  why all three suites are run together.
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

## Adding tests

- **C**: add `tests/c/my_prog.c`, add `my_prog` to `C_PROGS`, run `make c-hex c`. Optionally save
  its output as `tests/c/my_prog.expected`.

- **Directed**: add `tests/directed/my_test.S`, add `my_test` to `DIRECTED` in the Makefile, run
  `make hex directed`.
- **Random**: `make random-hex SEEDS="21 22 23"` writes `tests/random/random_21.S` etc. and builds them.
- **Unit**: add `tb/unit/tb_<name>.sv` with a module of the same name that prints `PASS` / `FAIL`,
  and add it to `UNIT_TESTS` in the Makefile.
