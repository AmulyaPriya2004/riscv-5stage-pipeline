# Instruction set

The core implements 37 instructions of the RISC-V base integer set RV32I. This page lists every
one of them with its encoding, what it does, how many cycles it takes, and which tests check it.
The encodings in the tables were checked against the GNU assembler.

## Summary

| Group | Instructions | Count |
|-------|--------------|------:|
| Register ALU   | `add sub sll slt sltu xor srl sra or and` | 10 |
| Immediate ALU  | `addi slti sltiu xori ori andi slli srli srai` | 9 |
| Loads          | `lb lh lw lbu lhu` | 5 |
| Stores         | `sb sh sw` | 3 |
| Branches       | `beq bne blt bge bltu bgeu` | 6 |
| Jumps          | `jal jalr` | 2 |
| Upper immediate | `lui auipc` | 2 |
| **Total** | | **37** |

## Instruction formats

All instructions are 32 bits. The register fields are always in the same place, which keeps the
decoder simple. The immediate is built by `imm_gen.sv` and is always sign-extended (bit 31 of
the instruction is the sign).

```
          31          25 24      20 19    15 14  12 11          7 6       0
R-type   |    funct7    |   rs2    |  rs1  |funct3|      rd      | opcode  |
I-type   |        imm[11:0]        |  rs1  |funct3|      rd      | opcode  |
S-type   |  imm[11:5]   |   rs2    |  rs1  |funct3|   imm[4:0]   | opcode  |
B-type   | imm[12|10:5] |   rs2    |  rs1  |funct3| imm[4:1|11]  | opcode  |
U-type   |               imm[31:12]               |      rd      | opcode  |
J-type   |         imm[20|10:1|11|19:12]          |      rd      | opcode  |
```

- B and J immediates are multiples of 2: bit 0 is always 0 and is not stored.
- The shifts by an immediate (`slli`, `srli`, `srai`) use the I format: the shift amount is
  `imm[4:0]` and `imm[11:5]` works like funct7 (`0100000` for `srai`).

In the tables: `imm` is the sign-extended immediate, `M8`/`M16`/`M32` is a byte / half-word /
word in data memory, and `pc` is the address of the instruction itself.

### Register ALU

| Instruction | Format | opcode | funct3 | funct7 | Operation | Tested by |
|-------------|:------:|:------:|:------:|:------:|-----------|-----------|
| `add x1, x2, x3` | R | `0110011` | `000` | `0000000` | rd = rs1 + rs2 | rv32ui `add`, `alu_test`, random |
| `sub x1, x2, x3` | R | `0110011` | `000` | `0100000` | rd = rs1 - rs2 | rv32ui `sub`, `alu_test`, random |
| `sll x1, x2, x3` | R | `0110011` | `001` | `0000000` | rd = rs1 << rs2[4:0] | rv32ui `sll`, `alu_test`, random |
| `slt x1, x2, x3` | R | `0110011` | `010` | `0000000` | rd = (rs1 < rs2) ? 1 : 0 (signed) | rv32ui `slt`, `alu_test`, random |
| `sltu x1, x2, x3` | R | `0110011` | `011` | `0000000` | rd = (rs1 < rs2) ? 1 : 0 (unsigned) | rv32ui `sltu`, `alu_test`, random |
| `xor x1, x2, x3` | R | `0110011` | `100` | `0000000` | rd = rs1 ^ rs2 | rv32ui `xor`, `alu_test`, random |
| `srl x1, x2, x3` | R | `0110011` | `101` | `0000000` | rd = rs1 >> rs2[4:0] (logical) | rv32ui `srl`, `alu_test`, random |
| `sra x1, x2, x3` | R | `0110011` | `101` | `0100000` | rd = rs1 >> rs2[4:0] (arithmetic) | rv32ui `sra`, `alu_test`, random |
| `or x1, x2, x3` | R | `0110011` | `110` | `0000000` | rd = rs1 \| rs2 | rv32ui `or`, `alu_test`, random |
| `and x1, x2, x3` | R | `0110011` | `111` | `0000000` | rd = rs1 & rs2 | rv32ui `and`, `alu_test`, random |

### Immediate ALU

| Instruction | Format | opcode | funct3 | funct7 | Operation | Tested by |
|-------------|:------:|:------:|:------:|:------:|-----------|-----------|
| `addi x1, x2, 5` | I | `0010011` | `000` | - | rd = rs1 + imm | rv32ui `addi`, `alu_test`, random |
| `slti x1, x2, 5` | I | `0010011` | `010` | - | rd = (rs1 < imm) ? 1 : 0 (signed) | rv32ui `slti`, `alu_test`, random |
| `sltiu x1, x2, 5` | I | `0010011` | `011` | - | rd = (rs1 < imm) ? 1 : 0 (unsigned) | rv32ui `sltiu`, `alu_test`, random |
| `xori x1, x2, 5` | I | `0010011` | `100` | - | rd = rs1 ^ imm | rv32ui `xori`, `alu_test`, random |
| `ori x1, x2, 5` | I | `0010011` | `110` | - | rd = rs1 \| imm | rv32ui `ori`, `alu_test`, random |
| `andi x1, x2, 5` | I | `0010011` | `111` | - | rd = rs1 & imm | rv32ui `andi`, `alu_test`, random |
| `slli x1, x2, 5` | I | `0010011` | `001` | `0000000` | rd = rs1 << shamt | rv32ui `slli`, `alu_test`, random |
| `srli x1, x2, 5` | I | `0010011` | `101` | `0000000` | rd = rs1 >> shamt (logical) | rv32ui `srli`, `alu_test`, random |
| `srai x1, x2, 5` | I | `0010011` | `101` | `0100000` | rd = rs1 >> shamt (arithmetic) | rv32ui `srai`, `alu_test`, random |

### Loads

| Instruction | Format | opcode | funct3 | funct7 | Operation | Tested by |
|-------------|:------:|:------:|:------:|:------:|-----------|-----------|
| `lb x1, 4(x2)` | I | `0000011` | `000` | - | rd = sign-extend(M8[rs1 + imm]) | rv32ui `lb`, `mem_test`, random |
| `lh x1, 4(x2)` | I | `0000011` | `001` | - | rd = sign-extend(M16[rs1 + imm]) | rv32ui `lh`, `mem_test`, random |
| `lw x1, 4(x2)` | I | `0000011` | `010` | - | rd = M32[rs1 + imm] | rv32ui `lw`, `mem_test`, random |
| `lbu x1, 4(x2)` | I | `0000011` | `100` | - | rd = zero-extend(M8[rs1 + imm]) | rv32ui `lbu`, `mem_test`, random |
| `lhu x1, 4(x2)` | I | `0000011` | `101` | - | rd = zero-extend(M16[rs1 + imm]) | rv32ui `lhu`, `mem_test`, random |

### Stores

| Instruction | Format | opcode | funct3 | funct7 | Operation | Tested by |
|-------------|:------:|:------:|:------:|:------:|-----------|-----------|
| `sb x1, 4(x2)` | S | `0100011` | `000` | - | M8[rs1 + imm] = rs2[7:0] | rv32ui `sb`, `mem_test`, random |
| `sh x1, 4(x2)` | S | `0100011` | `001` | - | M16[rs1 + imm] = rs2[15:0] | rv32ui `sh`, `mem_test`, random |
| `sw x1, 4(x2)` | S | `0100011` | `010` | - | M32[rs1 + imm] = rs2 | rv32ui `sw`, `mem_test`, random |

### Branches

| Instruction | Format | opcode | funct3 | funct7 | Operation | Tested by |
|-------------|:------:|:------:|:------:|:------:|-----------|-----------|
| `beq x1, x2, label` | B | `1100011` | `000` | - | if (rs1 == rs2) pc = pc + imm | rv32ui `beq`, `branch_test`, random |
| `bne x1, x2, label` | B | `1100011` | `001` | - | if (rs1 != rs2) pc = pc + imm | rv32ui `bne`, `branch_test`, random |
| `blt x1, x2, label` | B | `1100011` | `100` | - | if (rs1 < rs2) pc = pc + imm (signed) | rv32ui `blt`, `branch_test`, random |
| `bge x1, x2, label` | B | `1100011` | `101` | - | if (rs1 >= rs2) pc = pc + imm (signed) | rv32ui `bge`, `branch_test`, random |
| `bltu x1, x2, label` | B | `1100011` | `110` | - | if (rs1 < rs2) pc = pc + imm (unsigned) | rv32ui `bltu`, `branch_test`, random |
| `bgeu x1, x2, label` | B | `1100011` | `111` | - | if (rs1 >= rs2) pc = pc + imm (unsigned) | rv32ui `bgeu`, `branch_test`, random |

### Jumps

| Instruction | Format | opcode | funct3 | funct7 | Operation | Tested by |
|-------------|:------:|:------:|:------:|:------:|-----------|-----------|
| `jal x1, label` | J | `1101111` | - | - | rd = pc + 4; pc = pc + imm | rv32ui `jal`, `branch_test`, random |
| `jalr x1, 4(x2)` | I | `1100111` | `000` | - | rd = pc + 4; pc = (rs1 + imm) & ~1 | rv32ui `jalr`, `branch_test` |

### Upper immediate

| Instruction | Format | opcode | funct3 | funct7 | Operation | Tested by |
|-------------|:------:|:------:|:------:|:------:|-----------|-----------|
| `lui x1, 0x12345` | U | `0110111` | - | - | rd = imm << 12 | rv32ui `lui`, `alu_test`, random |
| `auipc x1, 0x12345` | U | `0010111` | - | - | rd = pc + (imm << 12) | rv32ui `auipc`, `alu_test` |

**Tested by:** every instruction has its own official rv32ui compliance test (same name), a
directed test, and, except for `auipc` and `jalr`, also appears in the random tests. See
[verification.md](verification.md).

## Cycles per instruction

Without memory wait states. Every instruction finishes one cycle after the one before it, plus
the extra cycles below (see [hazards.md](hazards.md) for why).

| Instruction | Cycles | Extra cycles when ... |
|-------------|:------:|-----------------------|
| ALU, `lui`, `auipc` | 1 | - (results are forwarded) |
| load | 1 | +1 if the next instruction uses the loaded value; +2 if that next instruction is a branch or `jalr`; +1 if a branch or `jalr` two instructions later uses it |
| store | 1 | - |
| branch, not taken | 1 | +1 if an operand comes from the ALU instruction right before; +2 if it comes from a load right before; +1 if it comes from a load two instructions before |
| branch, taken | 2 | the same extras as a branch that is not taken |
| `jal` | 2 | - |
| `jalr` | 2 | the same extras as a branch, for `rs1` |

Each memory wait state adds one more cycle (the whole pipeline waits). Measured averages for real
programs are in [performance.md](performance.md).

## How an instruction is decoded

1. `control.sv` looks only at the **opcode** and sets the main control signals (RegWrite,
   MemRead, MemWrite, MemtoReg, ALUSrc, ALUOp, Branch, and `alu_src_a`, `jal`, `jalr`).
   The table is in [architecture.md](architecture.md#control-signals).
2. `alu_control.sv` uses ALUOp, **funct3** and **funct7[5]** (instruction bit 30) to choose the
   ALU operation. Bit 30 only matters for `sub`, `sra` and `srai`.
3. `branch_unit.sv` uses **funct3** to choose the branch comparison.
4. `load_store_unit.sv` uses **funct3** to choose the size and sign extension of loads and stores.

## Instructions that are not supported

| Instructions | What the core does |
|--------------|-------------------|
| `fence`, `fence.i` | nothing (nop). With separate instruction and data memories, `fence.i` cannot make new code visible, so self-modifying code does not work. |
| `ecall`, `ebreak` | nothing (nop): there are no traps |
| CSR instructions (`csrrw`, `csrr`, ...) | nothing (nop): there are no CSRs, `rd` is not written |
| other unknown opcodes | nothing (nop) |
| M extension (`mul`, `div`, `rem`, ...) | **not detected**: they use the same opcode as `add` etc. with `funct7 = 0000001`, and only instruction bit 30 (`funct7[5]`) is decoded, so they run as the base instruction with the same funct3 (`mul` gives the result of `add`) |

These were checked in simulation (`mul` with 6 and 7 gave 13, and `ecall` / `csrr` left the
registers unchanged). Compile C code with `-march=rv32i`, so the compiler never generates M
extension instructions; it calls `libgcc` for multiply and divide instead.

## Pseudo-instructions

The assembler turns these into the instructions above, so they all work in test programs:

| Pseudo-instruction | Becomes |
|--------------------|---------|
| `nop` | `addi x0, x0, 0` |
| `li rd, value` | `addi`, or `lui` + `addi` for large values |
| `la rd, label` | `auipc` + `addi` |
| `mv rd, rs` | `addi rd, rs, 0` |
| `not rd, rs` / `neg rd, rs` | `xori rd, rs, -1` / `sub rd, x0, rs` |
| `j label` / `call label` | `jal x0, label` / `jal ra, label` (or `auipc` + `jalr`) |
| `ret` / `jr rs` | `jalr x0, 0(ra)` / `jalr x0, 0(rs)` |
| `beqz`, `bnez`, `bltz`, ... | branches with `x0` as one operand |
| `bgt`, `ble`, `bgtu`, `bleu` | `blt` / `bge` / `bltu` / `bgeu` with the operands swapped |
| `seqz rd, rs` / `snez rd, rs` | `sltiu rd, rs, 1` / `sltu rd, x0, rs` |
