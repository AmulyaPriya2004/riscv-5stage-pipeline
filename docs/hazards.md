# Hazard handling

A pipeline overlaps instructions, so an instruction can need a value that an older instruction has
not written yet (data hazard), or the pipeline can fetch the wrong instructions after a branch
(control hazard). This page explains how the core handles each case, with cycle-by-cycle diagrams.

All cases are handled by two units:

- `forwarding_unit.sv`: sends new results back to where they are needed, without waiting
- `hazard_unit.sv`: stalls (holds PC and IF/ID, puts a bubble in EX), flushes, and freezes the
  pipeline during memory wait states

## No hazard

![No hazards](images/timing_ideal.svg)

## 1. Forwarding into EX

The forwarding unit compares the source registers of the instruction in EX with the destination
registers of the two older instructions. These are the same conditions as in the book:

```
if (EX/MEM.RegWrite and EX/MEM.rd != 0 and EX/MEM.rd == ID/EX.rs1)        ForwardA = 10
else if (MEM/WB.RegWrite and MEM/WB.rd != 0 and MEM/WB.rd == ID/EX.rs1)   ForwardA = 01
else                                                                      ForwardA = 00
```

ForwardB is the same for `rs2`. EX/MEM is checked first because it holds the newer value
(for example `addi x1,x1,1` twice in a row). `x0` is never forwarded.

An instruction three places later reads the value in ID in the same cycle it is written in WB.
The register file passes the write data straight through to the read port for that case.

![Forwarding](images/timing_forwarding.svg)

The store data (`rs2` of a store) goes through the ForwardB mux too, so `addi x5,...` followed by
`sw x5, 0(x6)` works without a stall.

## 2. Load-use stall

A load's data only comes out of memory at the end of MEM. The instruction right after it is already
in EX at that time, so forwarding cannot help. The hazard unit detects this in ID (book condition):

```
if (ID/EX.MemRead and ID/EX.rd != 0 and (ID/EX.rd == IF/ID.rs1 or ID/EX.rd == IF/ID.rs2))
    stall
```

On a stall the hazard unit sets PCWrite = 0 and IF/IDWrite = 0 (both hold their value) and sets
`id_ex_bubble`, which clears the control signals going into ID/EX. One cycle later the loaded
value is forwarded from MEM/WB.

![Load-use](images/timing_load_use.svg)

Like in the book, the check uses `rs2` even for instructions that have no `rs2` (for example
`addi`). That can cause an extra stall that is not needed, but it is never wrong.

## 3. Branches and jumps (control hazards)

The branch is decided in ID, like in the book's final datapath:

- The target adder computes `pc + imm` (branches, `jal`) or `(rs1 + imm) & ~1` (`jalr`).
- `branch_unit` compares the two register values (all six branch types).
- `id_take` = branch taken, or `jal`, or `jalr`.

The core always fetches `pc + 4` next. When `id_take` is high, the PC loads
the target and IF.Flush turns the instruction fetched in the same cycle into a nop. A taken branch
or a jump costs 1 cycle.

![Taken branch](images/timing_branch.svg)

### Branch operands that are not ready

Deciding in ID is earlier than EX, so the operands of the branch may not exist yet. The book
describes these cases in the section on reducing the delay of branches. The hazard unit stalls
in two extra cases (`branch_wait_ex` and `branch_wait_mem`):

```
uses_rs1 = branch or jalr
uses_rs2 = branch

branch_wait_ex  = ID/EX.RegWrite and ID/EX.rd != 0 and
                  ((uses_rs1 and ID/EX.rd == rs1) or (uses_rs2 and ID/EX.rd == rs2))

branch_wait_mem = EX/MEM.MemRead and EX/MEM.rd != 0 and
                  ((uses_rs1 and EX/MEM.rd == rs1) or (uses_rs2 and EX/MEM.rd == rs2))
```

If the value is an ALU result in EX/MEM, it is forwarded into the comparator (`forward_id_a/b`
from the forwarding unit). If it is in MEM/WB, the register file passes it through.

![Branch after ALU instruction](images/timing_branch_alu_stall.svg)

![Branch after load](images/timing_branch_load_stall.svg)

| Branch operand comes from | Stall cycles | Value comes from |
|---------------------------|:-----------:|------------------|
| ALU instruction right before | 1 | EX/MEM -> ID |
| load right before | 2 | register file (WB) |
| ALU instruction two before | 0 | EX/MEM -> ID |
| load two before | 1 | register file (WB) |
| three or more before | 0 | register file |

## 4. Memory wait states

When the instruction or data memory has `req = 1` and `ready = 0`, the hazard unit sets
`pipe_write = 0`, `pc_write = 0` and `if_id_write = 0`. Every register in the pipeline keeps its
value until the memory is ready. If one memory finishes before the other, its result is kept:
a finished data access is not sent again (`dmem_done`), and a finished fetch is not repeated
(`fetch_done`). See [memory_interface.md](memory_interface.md)
for the handshake.

![Memory wait](images/timing_mem_wait.svg)

## Priority

Only one action is taken per cycle. Highest priority first:

| Condition | PC | IF/ID | ID/EX | EX/MEM, MEM/WB |
|-----------|----|-------|-------|----------------|
| memory not ready                       | hold   | hold   | hold   | hold   |
| load-use or branch operand not ready   | hold   | hold   | bubble | update |
| branch taken / jump in ID              | target | flush  | update | update |
| normal                                 | pc + 4 | update | update | update |

- Memory first: while frozen nothing may change, including flushes.
- Stall before branch: if the branch operands are not ready, the branch decision is not valid yet,
  so it must not redirect the PC.

## Cost summary

| Event | Lost cycles |
|-------|------------:|
| taken branch, `jal`, `jalr` | 1 |
| load followed by a dependent instruction | 1 |
| branch right after the instruction that writes its operand | 1 |
| branch right after a load of its operand | 2 |
| memory wait state | 1 per wait state |

## Where this is tested

| Case | Unit test | Program tests |
|------|-----------|---------------|
| forwarding into EX | `tb_forwarding_unit` | `forward_test`, compliance, random |
| forwarding into ID | `tb_forwarding_unit` | `branch_hazard_test`, compliance, random |
| load-use stall | `tb_hazard_unit` | `load_use_test`, compliance, random |
| branch stalls | `tb_hazard_unit` | `branch_hazard_test`, `load_use_test`, random |
| flush | `tb_hazard_unit`, `tb_pipeline_regs` | `branch_test`, `branch_hazard_test` |
| memory freeze | `tb_hazard_unit`, `tb_memory` | every program with wait states (`make sweep`) |

See [verification.md](verification.md) for how often each case happens in the test runs.
