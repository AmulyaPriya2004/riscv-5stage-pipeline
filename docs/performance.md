# Performance analysis

How fast is the pipeline, where are the cycles lost, and how much do the design choices matter?
All numbers on this page come from `make perf`, which runs all 68 programs with 16 memory
wait-state settings (1,088 runs).

## How it is measured

**Instruction counter.** Every pipeline register carries a `valid` bit. It is 1 for a real
instruction and 0 for a bubble (stall) or a flushed instruction. When a valid instruction leaves
WB, the core pulses its `retire` output, the same idea as the `minstret` counter of real RISC-V
cores. While the pipeline is frozen the instruction stays in WB, so it is only counted once. The
testbench counts these `retire` pulses.

**End of a program.** Every program ends with a `sw` to TOHOST. The run ends when that store
**leaves WB**, so the count includes every instruction up to and including the final store, and
nothing after it. (An earlier version stopped when the store reached MEM. Then the count depended
on the memory timing: `alu_test` counted 137 instructions without wait states and 136 with one.)

**Where the cycles go.** The testbench keeps its own copy of the pipeline with one tag per stage:
a real instruction, or an empty slot and the reason it is empty (pipeline fill after reset,
load-use bubble, branch-stall bubble, flushed instruction). Every cycle is put into exactly one
group, decided at WB:

| Group | When |
|-------|------|
| instruction | a real instruction leaves WB |
| memory freeze | a memory is not ready, the whole pipeline waits |
| load-use / branch stall / flush / fill | WB holds an empty slot, and its tag says why |

At the end of every program the testbench prints a line like this (`make run` shows it too):

```
PERF cycles=25790 instret=20486 cpi=1.258 fill=4 load_use=413 branch_stall=1206 flush=3681 mem_freeze=0
```

Because every cycle lands in exactly one group, the groups always add up to the cycle count; that
is true by construction and not a test. The real checks of the measurement are:

- **The copy matches the core.** Every cycle (also while the pipeline is frozen), the testbench
  compares its tag in WB with the core's own `valid` bit in WB, and checks that `retire` pulses
  exactly when its copy says an instruction leaves WB. A wrong `retire` fails the run. (An earlier
  version counted the testbench tags instead of the `retire` pulses, so a broken `retire` output
  went unnoticed; the second review found this.)
- **The instruction count does not depend on timing.** `scripts/perf_report.py` refuses to write a
  report unless every program finishes exactly the same number of instructions under all 16
  wait-state settings, every run passed, and the runs are exactly every program in the test
  folders x every setting, each once.
- **Checked by hand:** `alu_test` runs straight through its code and counts 138 instructions. The
  final `sw` is the 138th instruction in its disassembly.
- **Two simulators:** Icarus and Verilator give exactly the same counters for every program.
- **An independent model:** the second review (on commit `f48c3e4`, before `c_test` was changed
  again) compared every finished instruction of all 68 programs with its own RISC-V model under
  randomly changing memory timing (97,524 instructions) and got the same instruction counts as
  the CSV.

(The `PERF` line cuts the CPI after three digits, the tables below round it, so `c_test` shows
1.258 in the line and 1.259 in the table.)

**How to reproduce:**

```sh
make perf      # about 10 seconds
```

This writes every run to `build/perf.csv`, the tables to `build/perf_report.md`, and redraws the
two charts on this page (`docs/images/perf_*.svg`). It stops with an error if any of the checks
above fails.

## 1. CPI without wait states

![Where the cycles go](images/perf_cpi_breakdown.svg)

| Program | Cycles | Instructions | CPI | Load-use | Branch stall | Flush | Lost cycles |
|---------|-------:|-------------:|----:|---------:|-------------:|------:|------------:|
| hello | 455 | 347 | 1.311 | 2 | 51 | 51 | 22.9 % |
| c_test | 25,790 | 20,486 | 1.259 | 413 | 1,206 | 3,681 | 20.6 % |
| fib_test | 9,334 | 6,114 | 1.527 | 640 | 967 | 1,609 | 34.5 % |
| sort_test | 498 | 359 | 1.387 | 28 | 52 | 55 | 27.1 % |
| compliance (38 programs) | 11,947 | 10,325 | 1.157 | 16 | 955 | 499 | 12.3 % |
| random (20 programs) | 12,497 | 10,733 | 1.164 | 219 | 1,085 | 380 | 13.5 % |

The same numbers as parts of the CPI (lost cycles divided by instructions):

| Program | CPI | = 1 | + load-use | + branch stall | + flush | + fill |
|---------|----:|----:|-----------:|---------------:|--------:|-------:|
| hello | 1.311 | 1 | 0.006 | 0.147 | 0.147 | 0.012 |
| c_test | 1.259 | 1 | 0.020 | 0.059 | 0.180 | 0.000 |
| fib_test | 1.527 | 1 | 0.105 | 0.158 | 0.263 | 0.001 |
| sort_test | 1.387 | 1 | 0.078 | 0.145 | 0.153 | 0.011 |
| compliance (38 programs) | 1.157 | 1 | 0.002 | 0.092 | 0.048 | 0.015 |
| random (20 programs) | 1.164 | 1 | 0.020 | 0.101 | 0.035 | 0.007 |

**Observations**

- For the **rows above** (single programs and suite totals) the CPI is between **1.16 and 1.53**.
  Single programs in the whole set range from **1.105** (`sra`, `srai`) to **2.0** (`simple`,
  which is only 4 instructions long, so the 4 fill cycles dominate). The ideal for a
  single-issue pipeline is 1.0.
- **Flushes are the biggest loss in the compiled C program** `c_test` (0.18), and also in the
  hand-written assembly `fib_test` (0.26). Every taken branch and every `jal` / `jalr` costs one
  cycle, and function calls and returns are always jumps. `fib_test` is recursive, so it makes
  many calls and has the highest CPI of the rows.
- **Load-use stalls are small** where the compiler was involved: 0.020 in `c_test` (GCC `-O2` puts
  other instructions between a load and its use when it can). They matter more in the
  hand-written `fib_test` (0.105, values are reloaded from the stack and used right away) and
  `sort_test` (0.078, two loads followed directly by the compare).
- **Branch stalls** come from branches right after the instruction that computes their operand.
  They are high in the compliance and random tests because every `CHECK` there is a `li`
  directly followed by a `bne` on the loaded value.
- The 4 fill cycles only matter for very short programs.

## 2. Deciding branches in ID instead of EX

This design follows the book's final datapath and decides branches in ID. The first version of
the project decided them in EX. The two cost the following:

| | Branch decided in ID (this design) | Branch decided in EX |
|---|---|---|
| taken branch / jump | 1 cycle | 2 cycles |
| branch right after the ALU instruction that writes its operand | 1 stall | 0 (forwarded in EX) |
| branch right after a load of its operand | 2 stalls | 1 stall (load-use) |

So the same program would take, with branches in EX:

```
cycles(EX) = cycles(ID) - branch stall cycles + flush cycles
```

This is an **estimate** from the counters, not a measurement of a second design. It was checked
against the two cycle counts that were measured with the old EX version (development log, step 2),
adding 1 cycle for the new end point: `alu_test` 141 + 1 = 142 and `fib_test` 9,975 + 1 = 9,976.
The formula gives exactly 142 and 9,976.

| Program | Branch in ID (measured) | Branch in EX (estimated) | EX needs more cycles | ID saves |
|---------|------------------------:|-------------------------:|---------------------:|---------:|
| hello | 455 | 455 | +0.0 % of ID | +0.0 % of EX |
| c_test | 25,790 | 28,265 | +9.6 % of ID | +8.8 % of EX |
| fib_test | 9,334 | 9,976 | +6.9 % of ID | +6.4 % of EX |
| sort_test | 498 | 501 | +0.6 % of ID | +0.6 % of EX |
| compliance (38 programs) | 11,947 | 11,491 | -3.8 % of ID | -4.0 % of EX |
| random (20 programs) | 12,497 | 11,792 | -5.6 % of ID | -6.0 % of EX |

"EX needs more cycles" is relative to the ID cycles, "ID saves" is relative to the EX cycles.

**Observations**

- For `c_test`, the C program with many branches and calls, deciding in ID saves an estimated
  **8.8 %** of the cycles of the EX version. For `hello` it makes no difference, and the
  hand-written assembly `fib_test` saves 6.4 %.
- For the **compliance and random tests** it is the other way round (EX would need 4-6 % fewer
  cycles), because almost every branch there depends on the instruction right before it.
- So the book's choice depends on the code. It pays off when taken branches and calls are common
  and branches do not directly follow the instruction that computes their operand. A compiler
  could reduce the branch stalls further by placing an independent instruction in between.
- Deciding in ID also costs hardware: a second comparator path with its own forwarding muxes in ID
  and two extra stall conditions in the hazard unit.

## 3. Memory wait states

![CPI against wait states](images/perf_wait_states.svg)

| Program | 0/0 | 1/0 | 2/0 | 3/0 | 0/1 | 0/2 | 0/3 | 1/1 | 2/2 | 3/3 |
|---------|----:|----:|----:|----:|----:|----:|----:|----:|----:|----:|
| hello | 1.31 | 2.47 | 3.63 | 4.79 | 1.78 | 2.25 | 2.72 | 2.48 | 3.64 | 4.80 |
| c_test | 1.26 | 2.44 | 3.62 | 4.80 | 1.43 | 1.60 | 1.77 | 2.46 | 3.66 | 4.86 |
| fib_test | 1.53 | 2.79 | 4.05 | 5.32 | 1.84 | 2.16 | 2.47 | 2.90 | 4.26 | 5.63 |
| sort_test | 1.39 | 2.55 | 3.72 | 4.88 | 1.68 | 1.97 | 2.26 | 2.63 | 3.87 | 5.11 |
| compliance (38 programs) | 1.16 | 2.22 | 3.28 | 4.35 | 1.19 | 1.23 | 1.26 | 2.22 | 3.29 | 4.35 |
| random (20 programs) | 1.16 | 2.21 | 3.25 | 4.29 | 1.34 | 1.52 | 1.69 | 2.23 | 3.29 | 4.36 |

(Columns are instruction memory / data memory wait states.)

**Observations**

- **Instruction memory wait states cost the most.** Each one adds about one cycle per instruction
  (`c_test`: 1.26, 2.44, 3.62, 4.80, so +1.18 per wait state), because almost every instruction
  needs its own fetch and the whole pipeline waits for it.
- **Keeping a finished fetch helps.** When a fetch finishes during a stall, the core keeps the
  instruction instead of fetching it again (see [memory_interface.md](memory_interface.md)). Before
  this, the CPI was exactly (N + 1) times the CPI without wait states; for `fib_test` (unchanged
  program) it was 3.05 / 6.11 at 1 / 3 instruction wait states, now it is 2.79 / 5.32, which is
  8.5-13 % fewer cycles.
- **Data memory wait states cost much less**, because only loads and stores wait. Each wait state
  adds roughly the fraction of loads and stores to the CPI: about 0.17 for `c_test`, only about
  0.03 for the compliance tests, which have few memory accesses.
- **When both are slow, most of the data wait is hidden** behind the fetch of the next
  instruction: 3/3 costs only 0-6 % more than 3/0, while 0/3 alone costs 9-108 % more than 0/0.
- **Conclusion:** instruction fetch is the bottleneck. With slow memory, an instruction cache or a
  buffer that fetches ahead would help far more than making the data memory faster.

## 4. What could make it faster

These are ideas with the numbers above as motivation. None of them is built or measured yet.

| Idea | Targets | Expected effect |
|------|---------|-----------------|
| Instruction cache / fetch-ahead buffer | instruction memory wait states | most of the +1.2 CPI per wait state |
| Instruction scheduling in the compiler | branch stalls, load-use stalls | most of the 0.06-0.16 branch stall CPI |
| Exact source-register decoding in the hazard unit | load-use stalls the book's simple rule adds for instructions without `rs2` | a small part of the load-use CPI |
| M extension (`mul` / `div`) | `libgcc` calls in C code | fewer instructions, not a lower CPI |

## Limitations of this analysis

- The programs are small (they fit in 4 KB). Larger programs could have a different mix.
- The memory models have a fixed number of wait states; real memories and caches vary.
- The EX numbers are estimates from the counters, checked against two real measurements.
- CPI is only half of performance. The clock frequency was not measured (no place and route), and
  deciding branches in ID puts a comparator into the ID stage, which can lengthen the clock period.
