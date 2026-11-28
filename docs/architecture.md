# Architecture

This page describes how the core is built: the stages, every module, the control signals and
the naming rules used in the RTL. Hazards have their own page ([hazards.md](hazards.md)), and so
does the memory interface ([memory_interface.md](memory_interface.md)).

## Overview

The core is a single-issue, in-order, 5-stage pipeline for a subset of RV32I. It follows the
final datapath of chapter 4 in *Computer Organization and Design, RISC-V Edition* (Patterson &
Hennessy, Figure 4.62). Branches are decided in ID, data hazards are handled by a forwarding unit in
EX and a hazard detection unit in ID.

![Pipeline overview](images/pipeline_overview.svg)

## Datapath

![Datapath](images/datapath.svg)

Each stage has its own color in all diagrams of this documentation:

| Stage | Color | What happens |
|-------|-------|--------------|
| IF  | green  | PC register, fetch from instruction memory, `pc + 4` |
| ID  | gray   | control, register read, immediate, branch compare and target, hazard detection |
| EX  | blue   | forwarding muxes, ALU control, ALU, `pc + 4` link value for jumps |
| MEM | yellow | data memory access, byte lanes, load sign extension |
| WB  | red    | MemtoReg mux, register write |

### IF: instruction fetch

- `pc_reg` holds the PC. It only updates when `pc_write` (PCWrite) is high.
- The next PC is `pc + 4`, or the branch/jump target from ID when `id_take` is high.
- The instruction memory is outside the core (in `riscv_top`). The core sends `imem_req` and
  `imem_addr = pc`, and the instruction comes back on `imem_rdata`.
- If the fetch finishes while IF/ID is held (a stall or a data memory wait), `fetch_done` and
  `fetch_instr_q` keep the instruction, so it is not fetched again. Holding IF/ID always holds the
  PC too, so the kept instruction always belongs to the current PC.
- `if_id_reg` stores `pc` and the instruction. IF.Flush replaces the instruction with a nop
  (`addi x0, x0, 0`).

### ID: decode and register read

- `control` decodes the opcode into the control signals (see table below).
- `regfile` reads `rs1` and `rs2`. A write in WB to the same register in the same cycle is passed
  straight through to the read port, so no extra forwarding from WB to ID is needed.
- `imm_gen` builds the immediate for the I, S, B, U and J formats. The B and J immediates already
  have the zero in bit 0, which is the "shift left 1" from the book's figure.
- Branch decision: two small muxes pick either the register value or the EX/MEM result
  (`forward_id_a/b`), then `branch_unit` compares them. The target adder computes `pc + imm`, or
  `(rs1 + imm) & ~1` for `jalr`.
- `id_take` = (branch and condition true) or `jal` or `jalr`.
- `hazard_unit` decides stalls, the flush and the bubble. It is described in [hazards.md](hazards.md).
- `id_ex_reg` stores everything EX, MEM and WB need. Its `bubble` input is the "0" mux from the
  book: it clears all control signals so the instruction behaves like a nop.

### EX: execute

- `forwarding_unit` sets ForwardA / ForwardB. The two muxes pick the value from ID/EX, EX/MEM or
  MEM/WB.
- Operand A mux: `rs1` (normal), `pc` (`auipc`) or `0` (`lui`).
- ALUSrc mux: `rs2` or the immediate.
- `alu_control` turns ALUOp + funct3 + funct7[5] into the ALU operation.
- For `jal` / `jalr` the result is `pc + 4` instead of the ALU result (`link` mux), so the return
  address can be forwarded like any other result.
- `ex_mem_reg` stores the result, the store data (rs2 after forwarding), `rd` and the M/WB control.

### MEM: memory

- The data memory is outside the core. The core sends `dmem_req` for loads and stores, the address
  is the ALU result.
- If the access finishes while the pipeline is frozen (the instruction memory is still waiting),
  `dmem_done` stops it from being sent again and `dmem_rdata_q` keeps the load data. See
  [memory_interface.md](memory_interface.md).
- `load_store_unit` moves store data to the right byte lanes and makes the byte enables, and for
  loads it picks out the byte/half and sign or zero extends it.
- `mem_wb_reg` stores the ALU result, the load data, `rd` and the WB control.

### Valid bits

Every pipeline register also carries a `valid` bit: 1 for a real instruction, 0 for a bubble or
a flushed instruction. It does not change what the core computes. When a valid instruction leaves
WB the core pulses `retire`, which the testbench counts to get the CPI
(see [performance.md](performance.md)).

### WB: write back

- MemtoReg mux: load data or ALU result.
- The register file is written with `wb_rd`, `wb_reg_write` and `wb_data`.

## Module hierarchy

![Module hierarchy](images/module_hierarchy.svg)

![Top level](images/top_level.svg)

## Module reference

| Module | File | Stage | Ports (inputs -> outputs) |
|--------|------|-------|---------------------------|
| `riscv_top` | `rtl/riscv_top.sv` | top | `clk, rst` -> `retire`. Parameters `IMEM_WAIT`, `DMEM_WAIT` |
| `riscv_core` | `rtl/riscv_core.sv` | all | clock/reset, instruction port, data port. Parameter `RESET_PC` |
| `pc_reg` | `rtl/pc_reg.sv` | IF | `pc_write, next_pc` -> `pc` |
| `if_id_reg` | `rtl/if_id_reg.sv` | IF/ID | `en, flush, if_pc, if_instr` -> `id_pc, id_instr, id_valid` |
| `control` | `rtl/control.sv` | ID | `opcode` -> `reg_write, mem_read, mem_write, mem_to_reg, alu_src, alu_op, branch, alu_src_a, jal, jalr` |
| `regfile` | `rtl/regfile.sv` | ID / WB | `rs1_addr, rs2_addr, we, rd_addr, rd_data` -> `rs1_data, rs2_data` |
| `imm_gen` | `rtl/imm_gen.sv` | ID | `instr` -> `imm` |
| `branch_unit` | `rtl/branch_unit.sv` | ID | `a, b, funct3` -> `taken` |
| `hazard_unit` | `rtl/hazard_unit.sv` | ID | `id_rs1, id_rs2, id_branch, id_jalr, id_take, ex_rd, ex_reg_write, ex_mem_read, mem_rd, mem_mem_read, imem_req, imem_ready, dmem_req, dmem_ready` -> `pc_write, if_id_write, if_flush, id_ex_bubble, pipe_write` |
| `id_ex_reg` | `rtl/id_ex_reg.sv` | ID/EX | `en, bubble`, `id_*` data, control and valid -> `ex_*` |
| `forwarding_unit` | `rtl/forwarding_unit.sv` | EX (+ID) | `ex_rs1, ex_rs2, id_rs1, id_rs2, mem_reg_write, mem_rd, wb_reg_write, wb_rd` -> `forward_a, forward_b, forward_id_a, forward_id_b` |
| `alu_control` | `rtl/alu_control.sv` | EX | `alu_op, funct3, funct7_5` -> `alu_ctrl` |
| `alu` | `rtl/alu.sv` | EX | `a, b, alu_op` -> `result` |
| `ex_mem_reg` | `rtl/ex_mem_reg.sv` | EX/MEM | `en`, `ex_*` -> `mem_*` |
| `load_store_unit` | `rtl/load_store_unit.sv` | MEM | `funct3, byte_offset, store_data, rdata` -> `wdata, byte_en, load_data` |
| `mem_wb_reg` | `rtl/mem_wb_reg.sv` | MEM/WB | `en`, `mem_*` -> `wb_*` |
| `instr_mem` | `rtl/instr_mem.sv` | memory | `req, addr` -> `rdata, ready`. Parameters `DEPTH`, `WAIT_STATES` |
| `data_mem` | `rtl/data_mem.sv` | memory | `req, we, be, addr, wdata` -> `rdata, ready`. Parameters `DEPTH`, `WAIT_STATES` |
| `riscv_pkg` | `rtl/riscv_pkg.sv` | package | opcodes, ALUOp and ALU codes, mux encodings, `NOP` |

### Core ports

| Port | Dir | Width | Meaning |
|------|-----|------:|---------|
| `clk` | in | 1 | clock, everything works on the rising edge |
| `rst` | in | 1 | synchronous reset, active high. PC goes to `RESET_PC` (0); no data request and no `retire` while it is high |
| `imem_req` | out | 1 | instruction request (not in reset, and not while a finished fetch is kept) |
| `imem_addr` | out | 32 | PC |
| `imem_rdata` | in | 32 | instruction, valid when `imem_ready` is high |
| `imem_ready` | in | 1 | instruction memory is done |
| `dmem_req` | out | 1 | load or store in MEM |
| `dmem_we` | out | 1 | 1 = store |
| `dmem_be` | out | 4 | byte enables for stores |
| `dmem_addr` | out | 32 | byte address |
| `dmem_wdata` | out | 32 | store data, already on the right byte lanes |
| `dmem_rdata` | in | 32 | load data (whole word), valid when `dmem_ready` is high |
| `dmem_ready` | in | 1 | data memory is done |
| `retire` | out | 1 | one pulse per finished instruction (performance counting, like `minstret`) |

## Control signals

The main control (`control.sv`) only looks at the opcode. Signal names follow the book in
snake_case.

| Instruction | reg_write | mem_read | mem_write | mem_to_reg | alu_src | alu_op | branch | alu_src_a | jal | jalr |
|-------------|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| R-type      | 1 | 0 | 0 | 0 | 0 | 10 | 0 | rs1 | 0 | 0 |
| I-type ALU  | 1 | 0 | 0 | 0 | 1 | 11 | 0 | rs1 | 0 | 0 |
| load        | 1 | 1 | 0 | 1 | 1 | 00 | 0 | rs1 | 0 | 0 |
| store       | 0 | 0 | 1 | 0 | 1 | 00 | 0 | rs1 | 0 | 0 |
| branch      | 0 | 0 | 0 | 0 | 0 | 01 | 1 | rs1 | 0 | 0 |
| `jal`       | 1 | 0 | 0 | 0 | 0 | 00 | 0 | rs1 | 1 | 0 |
| `jalr`      | 1 | 0 | 0 | 0 | 0 | 00 | 0 | rs1 | 0 | 1 |
| `lui`       | 1 | 0 | 0 | 0 | 1 | 00 | 0 | zero | 0 | 0 |
| `auipc`     | 1 | 0 | 0 | 0 | 1 | 00 | 0 | pc | 0 | 0 |
| anything else | 0 | 0 | 0 | 0 | 0 | 00 | 0 | rs1 | 0 | 0 |

ALU control (`alu_control.sv`):

| ALUOp | Used by | ALU operation |
|-------|---------|---------------|
| 00 | loads, stores, `lui`, `auipc` | add |
| 01 | branches | subtract (not used, the compare is done in ID) |
| 10 | R-type | from funct3; `instr[30]` selects `sub` / `sra` |
| 11 | I-type ALU | from funct3; `instr[30]` only selects `srai` |

ALU operation codes (`riscv_pkg.sv`): the low 3 bits are funct3 and bit 3 is `instr[30]`, so
`add 0000, sub 1000, sll 0001, slt 0010, sltu 0011, xor 0100, srl 0101, sra 1101, or 0110, and 0111`.

## Supported instructions

| Type | Instructions |
|------|--------------|
| R-type ALU   | `add sub sll slt sltu xor srl sra or and` |
| I-type ALU   | `addi slti sltiu xori ori andi slli srli srai` |
| Loads        | `lb lh lw lbu lhu` |
| Stores       | `sb sh sw` |
| Branches     | `beq bne blt bge bltu bgeu` |
| Jumps        | `jal jalr` |
| Upper imm.   | `lui auipc` |

37 instructions. `fence`, `ecall`, `ebreak` and the CSR instructions decode as `nop`.
M-extension instructions (`mul`, `div`, ...) are not detected and must not be used.
Every instruction with its encoding, operation, cycle count and tests is in
[instruction_set.md](instruction_set.md).

## Naming rules in the RTL

- Every signal in `riscv_core.sv` starts with the stage that uses it: `if_`, `id_`, `ex_`, `mem_`,
  `wb_`. A pipeline register turns `id_x` into `ex_x`, `ex_x` into `mem_x`, and so on.
- Control signals use the book's names in snake_case (`reg_write` = RegWrite, `mem_to_reg` = MemtoReg).
- Instances are called `u_<name>`.
- Constants are in `riscv_pkg.sv` in capitals (`OP_LOAD`, `ALU_ADD`, `FWD_MEM`).
- Reset is synchronous and active high (`rst`).

## Memory map (test programs)

| Address | What |
|---------|------|
| `0x0000` | reset PC, start of code (instruction memory, 4 KB) |
| `0x0000 - 0x0FFF` | data memory (4 KB, only address bits [11:2] are decoded) |
| `0x2000` | where `.data` is linked; this is data word 0 |
| `0x0FF8` | CONSOLE: a store here prints one character (simulation only) |
| `0x0FFC` | TOHOST: a store here ends the test |
| `0x2F00` | top of the stack for C programs (`tests/c/link.ld`) |

Instruction and data memory are separate (Harvard), so the same address can mean different
things on the two ports.

## Differences from the book

- The book's figure only has `beq`. Here the comparator handles all six branches, and `jal`/`jalr`
  are also decided in ID.
- The figure leaves out forwarding into the comparator and the extra branch stalls (the text
  describes them). Both are built here.
- "Shift left 1" is inside the immediate generator.
- The register file writes on the clock edge and passes the write data through to the read ports,
  instead of "write in the first half of the cycle, read in the second half".
- Extra control for full RV32I: `alu_src_a`, `jal`, `jalr`, ALUOp `11`, and the `link` mux.
- Memories have a handshake and wait states instead of always answering in one cycle.

## Known limitations

- No exceptions, interrupts or CSRs. Misaligned loads/stores and jumps are not detected.
- `fence.i` is not supported (instruction and data memories are separate).
- The memory models read combinationally, which is fine for simulation but would need a change for
  FPGA block RAM. The core itself synthesizes cleanly (see
  [simulation_and_implementation.md](simulation_and_implementation.md)); no place and route was done,
  so the maximum clock frequency is not known yet.
