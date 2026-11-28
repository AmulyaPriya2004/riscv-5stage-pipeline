// Branches and jumps. A taken branch is checked with "j fail" right after
// it: if the branch is not taken, or the flush does not work, we end up
// in fail.

#include "macros.h"

TEST_START

    li   s0, 5
    li   s1, -3

    // beq
    li   gp, 1
    beq  s0, s0, 1f
    j    fail
1:  li   gp, 2
    beq  s0, s1, fail

    // bne
    li   gp, 3
    bne  s0, s1, 1f
    j    fail
1:  li   gp, 4
    bne  s0, s0, fail

    // blt (signed)
    li   gp, 5
    blt  s1, s0, 1f
    j    fail
1:  li   gp, 6
    blt  s0, s1, fail
    li   gp, 7
    blt  s0, s0, fail

    // bge (signed)
    li   gp, 8
    bge  s0, s1, 1f
    j    fail
1:  li   gp, 9
    bge  s0, s0, 1f
    j    fail
1:  li   gp, 10
    bge  s1, s0, fail

    // bltu (unsigned, -3 is a big number)
    li   gp, 11
    bltu s0, s1, 1f
    j    fail
1:  li   gp, 12
    bltu s1, s0, fail

    // bgeu
    li   gp, 13
    bgeu s1, s0, 1f
    j    fail
1:  li   gp, 14
    bgeu s0, s0, 1f
    j    fail
1:  li   gp, 15
    bgeu s0, s1, fail

    // the instructions after a taken jump must not change anything
    li   a0, 0
    j    1f
    addi a0, a0, 1
    addi a0, a0, 1
    addi a0, a0, 1
1:  CHECK(16, a0, 0)

    // branch operands coming from forwarding
    li   gp, 17
    li   a1, 5
    beq  a1, s0, 1f             // a1 from EX/MEM
    j    fail
1:

    // backward branch: sum 1..10
    li   a0, 0
    li   a1, 10
loop:
    add  a0, a0, a1
    addi a1, a1, -1
    bnez a1, loop
    CHECK(18, a0, 55)

    // jal writes pc + 4
    li   gp, 19
    jal  ra, 1f
2:  j    fail
1:  la   t0, 2b
    bne  ra, t0, fail

    // jalr
    li   gp, 20
    la   t0, 3f
    jalr ra, 0(t0)
4:  j    fail
3:  la   t1, 4b
    bne  ra, t1, fail

    // jalr clears bit 0 of the target
    // (if bit 0 was kept, pc is odd from here on; instruction memory ignores
    // the low address bits, so the only way to see it is to read the pc.
    // Compare with an absolute address, because la is pc-relative too.)
    li   gp, 21
    la   t0, jalr_target
    addi t0, t0, -8
    jalr ra, 9(t0)
    j    fail
jalr_target:
    auipc t1, 0
    lui   t2, %hi(jalr_target)
    addi  t2, t2, %lo(jalr_target)
    bne   t1, t2, fail

    // function call and return
    li   a0, 21
    call double_it
    CHECK(22, a0, 42)

    // a taken branch right after another taken branch
    li   gp, 23
    beq  zero, zero, 6f
    j    fail
6:  beq  zero, zero, 7f
    j    fail
7:

TEST_END

double_it:
    add  a0, a0, a0
    ret
