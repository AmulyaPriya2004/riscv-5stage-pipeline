#!/usr/bin/env python3
# Random instruction test generator.
#
# Writes a self-checking assembly program:
#   1. fill a small data area and all registers with random values
#   2. a random mix of ALU, load, store, branch and jal instructions
#   3. CHECK every register and every data word against the value that
#      the small RV32I model in this script calculated
#
# Source registers are often taken from the last few destinations, so the
# program is full of forwarding, load-use and branch hazards.
#
#   gen_random_test.py --seed 7 --count 250 -o tests/random/random_7.S

import argparse
import random

MASK = 0xFFFFFFFF

# x3 (gp) and x30/x31 (t5/t6) are used by the CHECK macros, x8 (s0) holds
# the data base address
POOL = [1, 2, 4, 5, 6, 7] + list(range(9, 30))
BASE = 0x800
DATA_WORDS = 16

R_OPS = ["add", "sub", "sll", "slt", "sltu", "xor", "srl", "sra", "or", "and"]
I_OPS = ["addi", "slti", "sltiu", "xori", "ori", "andi"]
SHIFT_I_OPS = ["slli", "srli", "srai"]
LOADS = {"lb": 1, "lh": 2, "lw": 4, "lbu": 1, "lhu": 2}
STORES = {"sb": 1, "sh": 2, "sw": 4}
BRANCHES = ["beq", "bne", "blt", "bge", "bltu", "bgeu"]


def signed(v):
    v &= MASK
    return v - (1 << 32) if v & 0x80000000 else v


def sext(v, bits):
    v &= (1 << bits) - 1
    return v - (1 << bits) if v & (1 << (bits - 1)) else v


# ---------------------------------------------------------------- model

class Model:
    def __init__(self):
        self.x = [0] * 32
        self.mem = {}           # byte address -> byte

    def read(self, r):
        return self.x[r]

    def write(self, r, v):
        if r != 0:
            self.x[r] = v & MASK

    def load(self, addr, size, is_signed):
        v = 0
        for i in range(size):
            v |= self.mem.get(addr + i, 0) << (8 * i)
        if is_signed:
            v = sext(v, 8 * size)
        return v & MASK

    def store(self, addr, size, v):
        for i in range(size):
            self.mem[addr + i] = (v >> (8 * i)) & 0xFF


def alu(op, a, b):
    sh = b & 31
    if op == "add":  return a + b
    if op == "sub":  return a - b
    if op == "sll":  return a << sh
    if op == "slt":  return 1 if signed(a) < signed(b) else 0
    if op == "sltu": return 1 if (a & MASK) < (b & MASK) else 0
    if op == "xor":  return a ^ b
    if op == "srl":  return (a & MASK) >> sh
    if op == "sra":  return signed(a) >> sh
    if op == "or":   return a | b
    if op == "and":  return a & b
    raise ValueError(op)


def branch_taken(op, a, b):
    if op == "beq":  return a == b
    if op == "bne":  return a != b
    if op == "blt":  return signed(a) < signed(b)
    if op == "bge":  return signed(a) >= signed(b)
    if op == "bltu": return a < b
    if op == "bgeu": return a >= b
    raise ValueError(op)


# ------------------------------------------------------------ generator

class Generator:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.model = Model()
        self.lines = []
        self.recent = []        # last destination registers
        self.label = 0

    def value(self):
        r = self.rng.random()
        if r < 0.15:
            return self.rng.choice([0, 1, MASK, 0x80000000, 0x7FFFFFFF, 0xFFFF, 0x8000])
        if r < 0.35:
            return self.rng.randint(-100, 100) & MASK
        return self.rng.getrandbits(32)

    def src(self):
        # prefer a register that was just written, to make hazards
        if self.recent and self.rng.random() < 0.6:
            return self.rng.choice(self.recent[-3:])
        if self.rng.random() < 0.05:
            return 0
        return self.rng.choice(POOL)

    def dst(self):
        if self.rng.random() < 0.04:
            return 0
        return self.rng.choice(POOL)

    def emit(self, text):
        self.lines.append("    " + text)

    def wrote(self, rd):
        if rd != 0:
            self.recent.append(rd)
            self.recent = self.recent[-6:]

    # Each make_* returns (assembly text, function that updates the model).

    def make_r(self):
        op = self.rng.choice(R_OPS)
        rd, rs1, rs2 = self.dst(), self.src(), self.src()
        def run(m):
            m.write(rd, alu(op, m.read(rs1), m.read(rs2)))
        return f"{op:6s} x{rd}, x{rs1}, x{rs2}", run, rd

    def make_i(self):
        if self.rng.random() < 0.3:
            op = self.rng.choice(SHIFT_I_OPS)
            imm = self.rng.randint(0, 31)
            alu_op = {"slli": "sll", "srli": "srl", "srai": "sra"}[op]
        else:
            op = self.rng.choice(I_OPS)
            imm = self.rng.randint(-2048, 2047)
            alu_op = {"addi": "add", "slti": "slt", "sltiu": "sltu",
                      "xori": "xor", "ori": "or", "andi": "and"}[op]
        rd, rs1 = self.dst(), self.src()
        def run(m):
            m.write(rd, alu(alu_op, m.read(rs1), imm & MASK))
        return f"{op:6s} x{rd}, x{rs1}, {imm}", run, rd

    def make_lui(self):
        rd = self.dst()
        imm = self.rng.getrandbits(20)
        def run(m):
            m.write(rd, imm << 12)
        return f"{'lui':6s} x{rd}, {imm:#x}", run, rd

    def make_load(self):
        op = self.rng.choice(list(LOADS))
        size = LOADS[op]
        off = self.rng.randrange(0, DATA_WORDS * 4, size)
        rd = self.dst()
        def run(m):
            m.write(rd, m.load(BASE + off, size, not op.endswith("u")))
        return f"{op:6s} x{rd}, {off}(s0)", run, rd

    def make_store(self):
        op = self.rng.choice(list(STORES))
        size = STORES[op]
        off = self.rng.randrange(0, DATA_WORDS * 4, size)
        rs2 = self.src()
        def run(m):
            m.store(BASE + off, size, m.read(rs2))
        return f"{op:6s} x{rs2}, {off}(s0)", run, 0

    def make_simple(self):
        kind = self.rng.random()
        if kind < 0.45:
            return self.make_r()
        if kind < 0.85:
            return self.make_i()
        return self.make_lui()

    def gen_skip_block(self, head_text, taken):
        """A forward branch or jal over 1-3 simple instructions."""
        self.label += 1
        name = f"L{self.label}"
        skipped = [self.make_simple() for _ in range(self.rng.randint(1, 3))]
        self.emit(f"{head_text}, {name}")
        for text, run, rd in skipped:
            self.emit(text)
            if not taken:
                run(self.model)
                self.wrote(rd)
        self.lines.append(f"{name}:")

    def gen_one(self):
        r = self.rng.random()
        if r < 0.10:
            op = self.rng.choice(BRANCHES)
            rs1, rs2 = self.src(), self.src()
            taken = branch_taken(op, self.model.read(rs1), self.model.read(rs2))
            self.gen_skip_block(f"{op:6s} x{rs1}, x{rs2}", taken)
            return
        if r < 0.13:
            self.gen_skip_block(f"{'jal':6s} x0", True)
            return
        if r < 0.28:
            text, run, rd = self.make_load()
        elif r < 0.38:
            text, run, rd = self.make_store()
        else:
            text, run, rd = self.make_simple()
        self.emit(text)
        run(self.model)
        self.wrote(rd)

    def generate(self, count):
        m = self.model
        self.lines.append('#include "macros.h"')
        self.lines.append("")
        self.lines.append("TEST_START")

        self.emit(f"li     s0, {BASE:#x}")
        m.write(8, BASE)
        for i in range(DATA_WORDS):
            v = self.value()
            self.emit(f"li     t6, {v:#x}")
            self.emit(f"sw     t6, {4 * i}(s0)")
            m.store(BASE + 4 * i, 4, v)
        for r in POOL:
            v = self.value()
            self.emit(f"li     x{r}, {v:#x}")
            m.write(r, v)

        self.lines.append("")
        self.lines.append("    // random part")
        for _ in range(count):
            self.gen_one()

        self.lines.append("")
        self.lines.append("    // check registers")
        n = 1
        for r in [0] + POOL + [8]:
            self.emit(f"CHECK({n}, x{r}, {m.read(r):#x})")
            n += 1

        self.lines.append("    // check data area")
        for i in range(DATA_WORDS):
            self.emit(f"lw     x5, {4 * i}(s0)")
            self.emit(f"CHECK({n}, x5, {m.load(BASE + 4 * i, 4, False):#x})")
            n += 1

        self.lines.append("")
        self.lines.append("TEST_END")
        return "\n".join(self.lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description="random RV32I test generator")
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument("--count", type=int, default=250, help="number of random instructions")
    parser.add_argument("-o", "--output", required=True)
    args = parser.parse_args()

    text = Generator(args.seed).generate(args.count)
    header = f"// Generated by scripts/gen_random_test.py --seed {args.seed} --count {args.count}\n"
    with open(args.output, "w") as f:
        f.write(header + text)


if __name__ == "__main__":
    main()
