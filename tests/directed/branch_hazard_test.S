// Hazards caused by deciding branches in ID:
//  - operand written by the instruction right before -> 1 stall
//  - operand written by a load right before           -> 2 stalls
//  - operand forwarded from EX/MEM into the comparator
//  - only one instruction after a taken branch is flushed

#include "macros.h"

TEST_START

    li   s0, 0x200
    li   a0, 7
    sw   a0, 0(s0)

    // ALU result needed by the very next branch
    li   gp, 1
    li   a1, 7
    beq  a1, a0, 1f
    j    fail
1:
    // one instruction in between: forwarded from EX/MEM into ID
    li   gp, 2
    li   a1, 7
    nop
    beq  a1, a0, 1f
    j    fail
1:
    // two in between: comes through the register file
    li   gp, 3
    li   a1, 7
    nop
    nop
    beq  a1, a0, 1f
    j    fail
1:
    // load right before the branch
    li   gp, 4
    lw   a1, 0(s0)
    beq  a1, a0, 1f
    j    fail
1:
    // load two before the branch
    li   gp, 5
    lw   a1, 0(s0)
    nop
    beq  a1, a0, 1f
    j    fail
1:
    // not taken branches with fresh operands must not jump
    li   gp, 6
    li   a1, 8
    beq  a1, a0, fail
    lw   a1, 0(s0)
    bne  a1, a0, fail

    // dependency on rs2
    li   gp, 7
    li   a1, 7
    beq  a0, a1, 1f
    j    fail
1:
    // jalr right after the instruction that makes its address
    li   gp, 8
    la   t0, 2f
    jalr ra, 0(t0)
    j    fail
2:
    // jalr right after a load of its address
    li   gp, 9
    la   t0, 3f
    sw   t0, 4(s0)
    lw   t1, 4(s0)
    jalr ra, 0(t1)
    j    fail
3:
    // branch right after jal uses the return address
    li   gp, 10
    la   t0, 4f
    jal  ra, 4f
4:  bne  ra, t0, fail

    // the instruction after a taken branch is flushed
    li   a2, 0
    beq  zero, zero, 5f
    addi a2, a2, 1
5:  CHECK(11, a2, 0)

    // loop where the branch depends on the instruction right before it
    li   a0, 0
    li   a1, 5
6:  addi a0, a0, 2
    addi a1, a1, -1
    bnez a1, 6b
    CHECK(12, a0, 10)

TEST_END
