// Data forwarding: EX/MEM -> EX, MEM/WB -> EX, and the register file bypass.

#include "macros.h"

TEST_START

    // distance 1: forward from EX/MEM
    li   a0, 5
    addi a1, a0, 1
    CHECK(1, a1, 6)

    // distance 2: forward from MEM/WB
    li   a0, 10
    nop
    addi a1, a0, 1
    CHECK(2, a1, 11)

    // distance 3: written and read in the same cycle (register file bypass)
    li   a0, 20
    nop
    nop
    addi a1, a0, 1
    CHECK(3, a1, 21)

    // both operands forwarded, from different stages
    li   a0, 7
    li   a1, 8
    add  a2, a0, a1             // a0 from MEM/WB, a1 from EX/MEM
    CHECK(4, a2, 15)

    // the newest value must win (EX/MEM over MEM/WB)
    li   a0, 1
    addi a0, a0, 1
    addi a0, a0, 1
    CHECK(5, a0, 3)

    // long dependency chain
    li   a0, 1
    add  a0, a0, a0
    add  a0, a0, a0
    add  a0, a0, a0
    add  a0, a0, a0
    CHECK(6, a0, 16)

    // x0 is never forwarded
    addi x0, x0, 5
    add  a1, x0, x0
    CHECK(7, a1, 0)
    addi x0, x0, 5
    nop
    add  a1, x0, x0
    CHECK(8, a1, 0)

    // store data forwarded
    li   a0, 0x55
    sw   a0, 0(zero)            // from EX/MEM
    lw   a1, 0(zero)
    CHECK(9, a1, 0x55)
    li   a0, 0x66
    nop
    sw   a0, 4(zero)            // from MEM/WB
    lw   a1, 4(zero)
    CHECK(10, a1, 0x66)

    // store base address forwarded
    li   s0, 0x123
    li   a0, 0x100
    sw   s0, 8(a0)
    lw   a1, 0x108(zero)
    CHECK(11, a1, 0x123)

    // lui result forwarded
    lui  a0, 0x1
    addi a1, a0, 1
    CHECK(12, a1, 0x1001)

    // jal return address forwarded
    jal  ra, jal_next
jal_next:
    mv   a1, ra
    la   a2, jal_next
    li   gp, 13
    bne  a1, a2, fail

TEST_END
