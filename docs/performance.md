# Performance analysis

How fast is the pipeline, where are the cycles lost, and how much do the design choices matter?
All numbers on this page come from `make perf`, which runs all 68 programs with 16 memory
wait-state settings (1,088 runs).

## How it is measured

**Instruction counter.** Every pipeline register carries a `valid` bit. It is 1 for a real
instruction and 0 for a bubble (stall) or a flushed instruction. When a valid instruction leaves
WB, the core pulses its `retire` output, the same idea as the `minstret` counter of real RISC-V
cores. While the pipeline is frozen the instruction stays in WB, so it is only counted once.

**Lost cycles.** The testbench puts every cycle into exactly one group:

| Group | When |
|-------|------|
| memory freeze | a memory is not ready, the whole pipeline waits |
| load-use stall | the hazard unit stalls for a load-use hazard |
| branch stall | the hazard unit stalls because a branch / `jalr` operand is not ready (and it is not a load-use) |
| flush | IF.Flush: a taken branch or jump throws away the fetched instruction |

At the end of every program the testbench prints a line like this (`make run` shows it too):

```
PERF cycles=25255 instret=20084 cpi=1.257 load_use=404 branch_stall=1175 flush=3589 mem_freeze=0
```

**Check of the counters.** If the counters are right, then

```
cycles = instructions + load-use + branch stall + flush + memory freeze + 3
```

where 3 is the time to fill the pipeline before the first instruction finishes. This holds
exactly for all 1,088 runs. The instruction count was also checked by hand for `alu_test`, which
runs straight through its code: 137 instructions counted, and the final store is instruction
number 137 in the disassembly. Icarus and Verilator give exactly the same counters for every
program.

**How to reproduce:**

```sh
make perf      # about 10 seconds
```

This writes every run to `build/perf.csv`, the tables to `build/perf_report.md`, and redraws the
two charts on this page (`docs/images/perf_*.svg`).

## 1. CPI without wait states

![Where the cycles go](images/perf_cpi_breakdown.svg)

| Program | Cycles | Instructions | CPI | Load-use | Branch stall | Flush | Lost cycles |
|---------|-------:|-------------:|----:|---------:|-------------:|------:|------------:|
| hello | 454 | 346 | 1.312 | 2 | 51 | 52 | 23.1 % |
| c_test | 25,255 | 20,084 | 1.257 | 404 | 1,175 | 3,589 | 20.5 % |
| fib_test | 9,333 | 6,113 | 1.527 | 640 | 967 | 1,610 | 34.5 % |
| sort_test | 497 | 358 | 1.388 | 28 | 52 | 56 | 27.4 % |
| compliance (38 programs) | 11,909 | 10,287 | 1.158 | 16 | 955 | 537 | 12.7 % |
| random (20 programs) | 12,477 | 10,713 | 1.165 | 219 | 1,085 | 400 | 13.7 % |

The same numbers as parts of the CPI (lost cycles divided by instructions):

| Program | CPI | = 1 | + load-use | + branch stall | + flush | + fill |
|---------|----:|----:|-----------:|---------------:|--------:|-------:|
| hello | 1.312 | 1 | 0.006 | 0.147 | 0.150 | 0.009 |
| c_test | 1.257 | 1 | 0.020 | 0.059 | 0.179 | 0.000 |
| fib_test | 1.527 | 1 | 0.105 | 0.158 | 0.263 | 0.000 |
| sort_test | 1.388 | 1 | 0.078 | 0.145 | 0.156 | 0.008 |
| compliance (38 programs) | 1.158 | 1 | 0.002 | 0.093 | 0.052 | 0.011 |
| random (20 programs) | 1.165 | 1 | 0.020 | 0.101 | 0.037 | 0.006 |

**Observations**

- The CPI is between **1.16 and 1.53**. The ideal for a single-issue pipeline is 1.0, so 13 % to
  35 % of the cycles are lost to hazards.
- **Flushes are the biggest loss in compiled C code** (0.18 for `c_test`, 0.26 for `fib_test`).
  Every taken branch and every `jal` / `jalr` costs one cycle, and function calls and returns are
  always jumps. `fib_test` is recursive, so it makes many calls and has the highest CPI.
- **Load-use stalls are small** where the compiler was involved: 0.020 in `c_test` (GCC `-O2` puts
  other instructions between a load and its use when it can). They matter more in the
  hand-written `fib_test` (0.105, values are reloaded from the stack and used right away) and
  `sort_test` (0.078, two loads followed directly by the compare).
- **Branch stalls** come from branches right after the instruction that computes their operand.
  They are high in the compliance and random tests because every `CHECK` there is a `li`
  directly followed by a `bne` on the loaded value.
- The 3 fill cycles only matter for very short programs.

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

**Check of this estimate:** the development log has two cycle counts measured with the old
EX version: `alu_test` 141 and `fib_test` 9,975 cycles. The formula gives 142 and 9,976. Both
are 1 cycle off because of the same end effect (the `j .` loop after the final store is flushed in
the last cycle, which the EX version never gets to). So the estimate is accurate to 1 cycle.

| Program | Branch in ID (measured) | Branch in EX (estimated) | Difference |
|---------|------------------------:|-------------------------:|-----------:|
| hello | 454 | 455 | +0.2 % |
| c_test | 25,255 | 27,669 | +9.6 % |
| fib_test | 9,333 | 9,976 | +6.9 % |
| sort_test | 497 | 501 | +0.8 % |
| compliance (38 programs) | 11,909 | 11,491 | -3.5 % |
| random (20 programs) | 12,477 | 11,792 | -5.5 % |

**Observations**

- For **real programs** (`c_test`, `fib_test`) deciding in ID is clearly better: the EX version
  would need 7 % to 10 % more cycles. They have many taken branches and calls and few branches
  that directly depend on the instruction before.
- For the **compliance and random tests** it is the other way round (EX would be 3.5 % to 5.5 %
  faster), because almost every branch there depends on the instruction right before it.
- So the book's choice depends on the code: it pays off for typical compiled code. The extra
  branch stalls could be reduced further by scheduling an independent instruction between the
  compare value and the branch (a compiler could do this).
- Deciding in ID also costs hardware: a second comparator path with its own forwarding muxes in ID
  and two extra stall conditions in the hazard unit.

## 3. Memory wait states

![CPI against wait states](images/perf_wait_states.svg)

| Program | 0/0 | 1/0 | 2/0 | 3/0 | 0/1 | 0/2 | 0/3 | 1/1 | 2/2 | 3/3 |
|---------|----:|----:|----:|----:|----:|----:|----:|----:|----:|----:|
| hello | 1.31 | 2.63 | 3.94 | 5.26 | 1.78 | 2.25 | 2.73 | 2.62 | 3.94 | 5.25 |
| c_test | 1.26 | 2.52 | 3.77 | 5.03 | 1.43 | 1.60 | 1.77 | 2.51 | 3.77 | 5.03 |
| fib_test | 1.53 | 3.05 | 4.58 | 6.11 | 1.84 | 2.16 | 2.47 | 3.05 | 4.58 | 6.11 |
| sort_test | 1.39 | 2.78 | 4.17 | 5.56 | 1.68 | 1.97 | 2.27 | 2.78 | 4.16 | 5.55 |
| compliance (38 programs) | 1.16 | 2.32 | 3.48 | 4.64 | 1.19 | 1.23 | 1.26 | 2.32 | 3.47 | 4.63 |
| random (20 programs) | 1.16 | 2.33 | 3.50 | 4.66 | 1.34 | 1.52 | 1.70 | 2.33 | 3.49 | 4.66 |

(Columns are instruction memory / data memory wait states.)

**Observations**

- **Instruction memory wait states multiply the CPI.** With N wait states the CPI is (N + 1) times
  the CPI without wait states (`c_test`: 1.26, 2.52, 3.77, 5.03). Every cycle of the fast run
  contains one instruction fetch, each fetch now takes N + 1 cycles, and the whole pipeline waits
  for it.
- **Data memory wait states cost much less**, because only loads and stores wait. Each wait state
  adds roughly the fraction of loads and stores to the CPI: about 0.17 for `c_test`, only about
  0.03 for the compliance tests, which have few memory accesses.
- **When both are slow, the data waits are hidden.** 2/2 gives the same CPI as 2/0, and 3/3 the
  same as 3/0. Both memories work at the same time, and the data access finishes while the next
  instruction is still being fetched (the MEM stage keeps the finished result, see
  [memory_interface.md](memory_interface.md)).
- **Conclusion:** instruction fetch is the bottleneck. With slow memory, an instruction cache or a
  prefetch buffer that fetches ahead while the pipeline waits would help far more than making the
  data memory faster.

## 4. What could make it faster

These are ideas with the numbers above as motivation. None of them is built or measured yet.

| Idea | Targets | Expected effect |
|------|---------|-----------------|
| Static prediction "backward branches taken" | flushes of loop branches | part of the 0.04-0.26 flush CPI |
| Branch target buffer | flushes of all taken branches and jumps | most of the flush CPI, more hardware |
| Instruction cache / prefetch buffer | instruction memory wait states | the (N + 1) factor above |
| Instruction scheduling in the compiler | branch stalls, load-use stalls | most of the 0.06-0.16 branch stall CPI |
| M extension (`mul` / `div`) | `libgcc` calls in C code | fewer instructions, not a lower CPI |

## Limitations of this analysis

- The programs are small (they fit in 4 KB). Larger programs could have a different mix.
- The memory models have a fixed number of wait states; real memories and caches vary.
- The EX numbers are estimates from the counters, checked against two real measurements.
- CPI is only half of performance. The clock frequency was not measured (no place and route), and
  deciding branches in ID puts a comparator into the ID stage, which can lengthen the clock period.
