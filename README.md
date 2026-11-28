# Five-Stage RISC-V Core

A single-issue, in-order, 5-stage pipelined RISC-V processor (RV32I subset) written in SystemVerilog.
It follows the final pipelined datapath of chapter 4 of *Computer Organization and Design, RISC-V
Edition* (Patterson & Hennessy, Figure 4.62): branches are decided in ID, with a forwarding unit in
EX and a hazard detection unit in ID.

![Pipeline overview](docs/images/pipeline_overview.svg)

## Features

- Classic 5 stages: Fetch, Decode, Execute, Memory, Writeback
- One file per block of the book's datapath: PC, pipeline registers, control, ALU control, ALU,
  register file, immediate generator, branch comparator, forwarding unit, hazard detection unit
- Operand forwarding from EX/MEM and MEM/WB into EX, and from EX/MEM into the branch comparator in ID
- Load-use stalls and branch operand stalls
- Branches and jumps decided in ID, so only one instruction is flushed (IF.Flush)
- Separate instruction and data memory ports with a request/ready handshake and wait-state support
- Runs real C programs (Hello World and a C feature test) through a small C runtime and a
  simulation console
- Verification: a unit testbench for every module, directed tests, the official rv32ui compliance
  tests, random tests and C programs, all run with 6 memory wait-state settings

## Datapath

![Datapath](docs/images/datapath.svg)

37 RV32I instructions are supported: all ALU, load, store, branch and jump instructions plus `lui`
and `auipc`. `fence`, `ecall`, `ebreak` and CSR instructions decode as `nop`. The full list with
encodings, operations and cycle counts is in [docs/instruction_set.md](docs/instruction_set.md).

| Event | Lost cycles |
|-------|------------:|
| taken branch, `jal`, `jalr` | 1 |
| load followed by a dependent instruction | 1 |
| branch right after the instruction that writes its operand | 1 |
| branch right after a load of its operand | 2 |
| memory wait state | 1 per wait state |

## Performance

The core counts finished instructions, so the testbench reports the CPI of every program
(`make perf` runs all programs with 16 wait-state settings):

| Program | CPI (no wait states) |
|---------|---------------------:|
| C feature test (`c_test`) | 1.26 |
| recursive Fibonacci | 1.53 |
| rv32ui compliance tests | 1.16 |

Taken branches and jumps cost the most in compiled code. Each instruction-memory wait state adds
about one cycle per instruction, while a slow data memory adds little. Deciding branches in ID
instead of EX saves an estimated 8.8 % of the cycles of `c_test` (estimate from the counters; it
does not help the compliance tests). Details: [docs/performance.md](docs/performance.md).

![Where the cycles go](docs/images/perf_cpi_breakdown.svg)

## Documentation

| Page | Contents |
|------|----------|
| [How to simulate and implement](docs/simulation_and_implementation.md) | tools, running tests, waveforms, your own programs, Verilator, synthesis / FPGA |
| [Performance analysis](docs/performance.md) | CPI, where the cycles go, branches in ID vs EX, effect of memory wait states |
| [Instruction set](docs/instruction_set.md) | all 37 instructions: encoding, operation, cycles, tests; unsupported instructions |
| [Architecture](docs/architecture.md) | stages, every module and its ports, control signals, naming rules, memory map |
| [Hazards](docs/hazards.md) | forwarding, stalls, flush and memory freeze, with cycle-by-cycle diagrams |
| [Memory interface](docs/memory_interface.md) | request / ready handshake, timing, byte lanes |
| [Verification](docs/verification.md) | all test suites, checkers, coverage, mutation check |
| [Development log](docs/development_log.md) | what was done, in order, with the reasons |

## Quick start

You need [Icarus Verilog](https://steveicarus.github.io/iverilog/) 11 or newer and Python 3.
Verilator (lint, second simulator) and Yosys (synthesis) are optional. All test programs are already built, a RISC-V GCC is only needed
to rebuild them.

```sh
make hello      # Hello World, written in C, running on the core
make            # unit tests + all programs
make regress    # lint + unit tests + all programs (6 wait-state settings) + reset and negative tests
make run PROG=tests/directed/hex/fib_test.hex    # one program with a register-write trace
make wave PROG=tests/directed/hex/fib_test.hex   # waveform in build/wave.vcd
make verilator  # all programs on Verilator as a second simulator
make synth      # Yosys synthesis of the core (pip install yowasp-yosys)
```

Step-by-step instructions are in [docs/simulation_and_implementation.md](docs/simulation_and_implementation.md).

Results:

| Check | Command | Result |
|-------|---------|--------|
| Lint | `make lint` | `verilator --lint-only -Wall` clean |
| Unit tests | `make unit` | 11 testbenches, about 55,000 checks, all pass |
| Programs | `make sweep` | 8 directed + 38 rv32ui compliance + 20 random + 2 C programs, each with 6 wait-state settings: 408 / 408 pass |
| Reset in the middle | `make reset-test` | directed, compliance and C programs, 6 reset points, 2 wait-state settings: 576 runs, 558 with the reset applied all pass, 18 skipped (program ended first) |
| Test flow | `make negative` | 5 programs that must fail (fake PASS, wrong or extra output, ...) + an X byte-enable self-test: each fails for its expected reason |
| Second simulator | `make verilator` | 136 / 136 pass, the same numbers as Icarus |
| Performance | `make perf` | 1,088 runs, all checks of the measurement pass |
| Synthesis (Yosys) | `make synth-xilinx` | `riscv_core`: about 2,390 LUTs, 1,502 flip-flops, no latches |
| Mutation check | by hand, see [verification](docs/verification.md) | 21 bugs put into the RTL on purpose: all caught |

`make regress` runs the first five rows.

## Project layout

```
rtl/                  the design (one module per file), rtl/files.f = compile order
tb/tb_top.sv          system testbench: runs a program, protocol and x0 checkers, hazard counters
tb/unit/              one unit testbench per RTL module
tests/directed/       hand-written assembly tests (hex/ = built programs)
tests/riscv-tests/    official rv32ui compliance tests (built), our env header, license
tests/random/         generated random tests (hex/ = built programs)
tests/c/              C programs (Hello World, c_test), crt0.S, printf, linker script
tests/negative/       programs that must fail (checks of the test flow)
tests/link.ld         memory map for all programs
scripts/              run_tests.py, gen_random_test.py, bin2hex.py
docs/                 documentation; docs/diagrams/make_diagrams.py draws docs/images/*.svg
```

## Reference

D. A. Patterson and J. L. Hennessy, *Computer Organization and Design RISC-V Edition:
The Hardware/Software Interface*, Morgan Kaufmann. Chapter 4, "The Processor".
