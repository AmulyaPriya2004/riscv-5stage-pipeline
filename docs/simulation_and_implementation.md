# How to simulate and implement the core

This guide goes from a fresh machine to running the tests, looking at waveforms, writing your own
program (assembly or C, including Hello World), and synthesizing the core for an FPGA. All commands are run from the top folder of the
repository.

## 1. Install the tools

| Tool | Needed for | Tested with |
|------|-----------|-------------|
| Icarus Verilog (11 or newer) | simulation (main simulator) | 12.0 |
| Python 3 | test runner, random test generator | 3.13 |
| GTKWave or Surfer | looking at waveforms | GTKWave 3.3.126 |
| Verilator 5 | lint, second simulator (optional) | 5.008 |
| RISC-V GCC (`riscv64-unknown-elf-gcc`) | compiling your own C / assembly programs (optional) | 14.2 |
| Yosys with the slang frontend | synthesis (optional) | yowasp-yosys 0.71 |

On Ubuntu / Debian:

```sh
sudo apt install iverilog gtkwave verilator python3 gcc-riscv64-unknown-elf
pip install --user yowasp-yosys        # Yosys, runs anywhere Python runs
```

`yowasp-yosys` installs into `~/.local/bin`, so make sure that folder is in your `PATH`.
You do **not** need the RISC-V GCC to run the tests: every program is already built in the
`hex/` folders.

Get the code:

```sh
git clone https://github.com/AmulyaPriya2004/riscv-5stage-pipeline.git
cd riscv-5stage-pipeline
```

## 2. Run the tests

```sh
make            # unit tests + all programs (no wait states, and imem 2 / dmem 3)
```

The end of the output should look like this:

```
All unit tests passed.
...
suite                        simulator          passed
------------------------------------------------------
tests/directed               sim_w0_0          8 / 8
tests/directed               sim_w2_3          8 / 8
tests/random                 sim_w0_0         20 / 20
...
All 136 runs passed.
```

Other targets:

| Command | What it does | Time |
|---------|--------------|------|
| `make unit` | the 11 unit testbenches | seconds |
| `make directed` / `make compliance` / `make random` | one program suite | about 1 s |
| `make hello` / `make c` | Hello World / all C programs | seconds |
| `make sweep` | all 68 programs with 6 wait-state settings | under a minute |
| `make perf` | CPI of all programs with 16 wait-state settings, tables and charts ([performance.md](performance.md)) | about 10 s |
| `make regress` | lint + unit + sweep + reset-test + negative | about a minute |
| `make reset-test` | directed, compliance and C programs with a reset in the middle (6 reset points); runs where the program ends before the reset are reported as skipped | seconds |
| `make negative` | programs that must FAIL, to check the test flow itself | seconds |
| `make verilator` | all programs on Verilator builds | under a minute |
| `make test CONFIGS="1_4 0_2"` | choose your own wait states (`<imem>_<dmem>`) | |

`make run`, `make wave` and `make hello` end with an error (exit status not 0) if the program
does not pass, so they can be used in scripts.

`make` builds one simulator per wait-state setting: `build/sim_w2_3` is the core with 2 wait
states on the instruction memory and 3 on the data memory.

## 3. Run one program

```sh
make run PROG=tests/directed/hex/fib_test.hex
```

This prints every register write and the hazard counters:

```
     5  x2  <= 00001000
     6  x2  <= 00000f00
     7  x10 <= 0000000a
     8  x1  <= 00000010
    ...
STATS fwd_ex_mem=... load_use=... flush=... imem_wait=0 dmem_wait=0
PASS  tests/directed/hex/fib_test.hex                9334 cycles  (imem wait 0, dmem wait 0)
PERF cycles=9334 instret=6114 cpi=1.526 fill=4 load_use=640 branch_stall=967 flush=1609 mem_freeze=0
```

The first number is the cycle, then the register and the value written. The `PERF` line gives
the number of cycles, finished instructions, the CPI and where the lost cycles went (see
[performance.md](performance.md)).
`WARNING: ... $readmemh ... Not enough words` is normal: the program is smaller than the 4 KB memory.

### Without make

The Makefile only wraps these commands:

```sh
# compile (choose the wait states with -P)
iverilog -g2012 -s tb_top -P tb_top.IMEM_WAIT=0 -P tb_top.DMEM_WAIT=0 \
         -c rtl/files.f -o build/sim tb/tb_top.sv

# run a program (+DHEX only for programs that have a .data.hex file)
vvp -n build/sim +HEX=tests/riscv-tests/hex/lw.hex +DHEX=tests/riscv-tests/hex/lw.data.hex

# options: +TRACE  +STATS  +VCD  +MAX_CYCLES=50000
#          +CONSOLE=out.txt   console output to a file instead of the screen
#          +RESET_AT=40       reset the core again after 40 cycles (the program starts over)
#          +SELFTEST_BE_X     testbench self-test: an unknown byte enable, the run must FAIL
```

A unit testbench:

```sh
iverilog -g2012 -s tb_alu -c rtl/files.f -o build/tb_alu tb/unit/tb_alu.sv
vvp -n build/tb_alu
```

`rtl/files.f` lists the RTL files in compile order. The package `riscv_pkg.sv` has to come first,
which is why `rtl/*.sv` (alphabetical order) does not work. Verilator reads the same list with
`-f rtl/files.f`, and the Makefile uses it too.

## 4. Look at the waveforms

```sh
make wave PROG=tests/directed/hex/load_use_test.hex
gtkwave build/wave.vcd          # or: surfer build/wave.vcd
```

Useful signals (under `tb_top.dut.u_core` unless noted):

| Signal | What it shows |
|--------|---------------|
| `clk`, `rst` (in `tb_top`) | clock and reset |
| `if_pc`, `id_instr` | the PC in IF and the instruction in ID |
| `id_take`, `id_target` | branch / jump decided in ID and where it goes |
| `pc_write`, `if_id_write`, `if_flush`, `id_ex_bubble`, `pipe_write` | hazard unit outputs: stall, flush, freeze |
| `u_hazard.load_use`, `u_hazard.branch_wait_ex`, `u_hazard.branch_wait_mem` | why the pipeline stalls |
| `forward_a`, `forward_b`, `forward_id_a`, `forward_id_b` | forwarding selects (10 = EX/MEM, 01 = MEM/WB) |
| `alu_result`, `ex_result` | ALU output, value that goes to EX/MEM |
| `wb_reg_write`, `wb_rd`, `wb_data` | register write in WB |
| `imem_req`, `imem_ready`, `dmem_req`, `dmem_we`, `dmem_addr`, `dmem_ready` (in `tb_top.dut`) | memory handshakes |

The cycle-by-cycle diagrams in [hazards.md](hazards.md) show what these signals should do for
each kind of hazard.

## 5. Write and run your own program

Create `tests/directed/my_test.S`:

```asm
#include "macros.h"

TEST_START
    li   a0, 6
    li   a1, 7
    add  a2, a0, a1
    CHECK(1, a2, 13)       // check 1: a2 must be 13

    li   s0, 0x200         // a data address (below 0xFFC)
    sw   a2, 0(s0)
    lw   a3, 0(s0)
    CHECK(2, a3, 13)
TEST_END
```

Then add `my_test` to `DIRECTED` in the Makefile and run:

```sh
make hex                                         # needs the RISC-V GCC
make run PROG=tests/directed/hex/my_test.hex
```

Rules:
- code starts at address 0; data memory is 4 KB (`0x000 - 0xFFF`), `0xFFC` is reserved for TOHOST
- do not keep values in `gp`, `t5` or `t6` (the macros use them)
- only the 37 supported RV32I instructions (no multiply, no CSRs)

### When a test fails

```
FAIL  tests/directed/hex/my_test.hex      check 2 failed  (imem wait 0, dmem wait 0)
```

1. Look for `CHECK(2, ...)` in the `.S` file: that is the value that was wrong.
2. Run it with `make run PROG=...` and look at the register writes just before the end.
3. `build/directed/my_test.dump` is the disassembly with addresses, to match `if_pc` in the waveform.
4. `make wave PROG=...` and look at the signals above around that point.

`timeout` means the program never stored to TOHOST, usually a branch that jumped somewhere wrong.
`checker errors` means the memory protocol checker or the x0 checker in `tb_top` found a problem.

## 6. Run a C program (Hello World)

```sh
make hello
```

```
Hello, World!
from a 5-stage RISC-V pipeline
PASS  tests/c/hex/hello.hex                           455 cycles  (imem wait 0, dmem wait 0)
PERF cycles=455 instret=347 cpi=1.311 fill=4 load_use=2 branch_stall=51 flush=51 mem_freeze=0
```

The program is [tests/c/hello.c](../tests/c/hello.c), compiled with GCC for RV32I and run on the
core. There is no operating system and no standard C library, so a few small files do that job:

| File | What it does |
|------|--------------|
| `tests/c/crt0.S` | startup: sets the stack pointer, clears `.bss`, calls `main()`, then stores the result to TOHOST (`main` returns 0 = pass) |
| `tests/c/console.c`, `console.h` | `putchar`, `puts`, `printf` (`%d %u %x %c %s`), `memset`, `memcpy` |
| `tests/c/link.ld` | code at `0x0`; constants, data and `.bss` at `0x2000` (data memory); stack from `0x2F00` down |
| console at `0x0FF8` | every store to this address prints one character in the simulator (done by `tb_top`) |

Things that are different from a normal PC program:

- **No multiply / divide instructions.** RV32I has none, so GCC calls helper functions from
  `libgcc` (`__mulsi3`, `__divsi3`, ...). The program is linked with `-lgcc`.
- **Constants live in data memory.** Instruction and data memory are separate and loads only
  see data memory, so the linker script puts `.rodata` (strings, `switch` tables) into `.data`.
  `<name>.data.hex` holds that part and is loaded with `+DHEX`.
- **Small.** 4 KB of code, about 3 KB for data and stack. No `malloc`, no files, no floating point.
- **The console only exists in simulation.** On an FPGA you would connect a UART at that address.

`make c` runs all C programs (with no wait states and with imem 2 / dmem 3) and compares what they
print with `tests/c/<name>.expected`:

- `hello`: Hello World
- `c_test`: 25 checks of what the compiler generates: multiply / divide / modulo through
  `libgcc`, recursion, sorting a global array, `.bss` cleared to zero, strings, structs and
  pointers, `signed`/`unsigned` `char` and `short`, function pointers, a `switch` jump table and
  shifts. It prints each result and returns the number of failures.

### Your own C program

1. Write `tests/c/my_prog.c`:
   ```c
   #include "console.h"

   int main(void)
   {
       int sum = 0;
       for (int i = 1; i <= 10; i++)
           sum += i * i;
       printf("sum of squares = %d\n", sum);
       return sum == 385 ? 0 : 1;      // 0 = pass
   }
   ```
2. Add `my_prog` to `C_PROGS` in the Makefile and build it: `make c-hex` (needs the RISC-V GCC).
3. Run it:
   ```sh
   vvp -n build/sim_w0_0 +HEX=tests/c/hex/my_prog.hex +DHEX=tests/c/hex/my_prog.data.hex
   ```
   (`make run PROG=tests/c/hex/my_prog.hex` also works, but then the printed text is mixed with
   the register trace.)
4. Save the printed lines as `tests/c/my_prog.expected` (exactly, including the last newline).
   This is needed before `make c` or `make test`: the runner compares the printed text byte for
   byte, and a program without an `.expected` file must print nothing.

Compiling by hand, without the Makefile:

```sh
riscv64-unknown-elf-gcc -march=rv32i -mabi=ilp32 -O2 -ffreestanding -nostdlib -nostartfiles -mno-relax \
    --param=min-pagesize=0 -T tests/c/link.ld -o hello.elf tests/c/crt0.S tests/c/console.c tests/c/hello.c -lgcc
riscv64-unknown-elf-objcopy -O binary -j .text hello.elf hello.bin   && python3 scripts/bin2hex.py hello.bin hello.hex
riscv64-unknown-elf-objcopy -O binary -j .data hello.elf hello.dbin  && python3 scripts/bin2hex.py hello.dbin hello.data.hex
vvp -n build/sim_w0_0 +HEX=hello.hex +DHEX=hello.data.hex
```

`--param=min-pagesize=0` stops a false GCC warning about writing to a small constant address
(the console).

## 7. Second simulator: Verilator

```sh
make verilator
```

This builds the same testbench with Verilator (`build/vsim_w0_0`, `build/vsim_w2_3`) and runs all
programs on it. Both simulators give exactly the same cycle count, instruction count and hazard
counters for every program, in both wait-state settings.

## 8. Implementation (synthesis)

### What is synthesizable

| Part | Synthesizable | Notes |
|------|:---:|-------|
| `riscv_core` and everything inside it | yes | checked with Yosys, see below |
| `instr_mem`, `data_mem` | for simulation | combinational read and no reset of the contents; fine for simulation, replace for FPGA (see below) |
| `riscv_top` | for simulation | connects the core to the simulation memories |
| `tb/` | no | testbenches |

### Synthesis with Yosys

```sh
make synth           # generic gates, report in build/synth_stat.txt
make synth-xilinx    # Xilinx 7-series LUTs / flip-flops, report in build/synth_xilinx_stat.txt
```

The flow reads the SystemVerilog with the slang frontend (`read_slang`), because the normal Yosys
reader does not accept package imports inside modules. With a different Yosys install use
`make synth YOSYS=yosys` (it needs the slang plugin).

Results for `riscv_core` (memories not included):

| Target | Result |
|--------|--------|
| Generic (`synth`) | 8,736 cells, 1,502 flip-flops, no latches, `check -assert` passes, 0 warnings |
| Xilinx 7-series (`synth_xilinx`) | about 2,390 LUTs (LUT2-LUT6), 1,502 flip-flops (FDRE/FDSE), 57 CARRY4 |

1,024 of the flip-flops are the register file (32 x 32 bits). It has a reset, so it is built
from flip-flops instead of LUT RAM; removing the reset of the register file would make it much
smaller on an FPGA. No place and route was done, so there is no maximum clock frequency yet.

### Putting it on an FPGA board

These are the steps to take the core to real hardware. They were **not** done in this project
(no FPGA tools or board were used), so treat them as a plan:

1. **Memories.** Replace `instr_mem` / `data_mem` with block RAM. Block RAM gives the read data one
   clock after the address, so raise `ready` one cycle after `req` (this is exactly 1 wait state,
   and the core is tested with 1, 2 and 3 wait states on both ports). Load the program with
   `$readmemh` in an `initial` block, which Vivado and Yosys both support for RAM init.
2. **Top-level wrapper.** The core has 172 port bits, too many for FPGA pins. Make a top module with
   only `clk`, a reset button and a few LEDs, with the core and both memories inside. For example,
   show the value stored to TOHOST (`0xFFC`) on the LEDs, so a passing test lights LED 0.
3. **Reset.** `rst` is synchronous and active high. Synchronize the reset button to the clock.
4. **Vivado (Xilinx).** Create a project and add the core files in the order of `rtl/files.f`
   (without `instr_mem.sv`, `data_mem.sv` and `riscv_top.sv`) plus your memories and wrapper, set the wrapper as top, and add a constraints file:
   ```tcl
   create_clock -period 20.000 -name clk [get_ports clk]     ;# 50 MHz to start with
   set_property PACKAGE_PIN <pin> [get_ports clk]            ;# from your board's manual
   ```
   Run synthesis and implementation and check the timing report. Lower the clock if timing fails.
5. **Open source flow.** For Lattice iCE40 / ECP5 boards: `read_slang` + `synth_ice40` / `synth_ecp5` in
   Yosys, then nextpnr for place and route.
