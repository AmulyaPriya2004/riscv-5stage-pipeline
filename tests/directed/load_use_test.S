// Load-use hazards: an instruction right after a load that needs its value
// must stall for one cycle and then get it from MEM/WB.

#include "macros.h"

TEST_START

    li   s0, 0x200              // base address
    li   a0, 77
    sw   a0, 0(s0)
    li   a0, 0x300
    sw   a0, 4(s0)              // a pointer to 0x300
    li   a0, 0x99
    sw   a0, 0x100(s0)          // value at 0x300

    // loaded value used as rs1
    lw   a1, 0(s0)
    addi a2, a1, 3
    CHECK(1, a2, 80)

    // loaded value used as rs2
    lw   a1, 0(s0)
    sub  a2, zero, a1
    CHECK(2, a2, -77)

    // one instruction in between: no stall, forward from MEM/WB
    lw   a1, 0(s0)
    nop
    addi a2, a1, 1
    CHECK(3, a2, 78)

    // loaded value used as an address (pointer chasing)
    lw   a1, 4(s0)
    lw   a2, 0(a1)
    CHECK(4, a2, 0x99)

    // loaded value stored right away
    lw   a1, 0(s0)
    sw   a1, 8(s0)
    lw   a2, 8(s0)
    CHECK(5, a2, 77)

    // loaded value used by a branch
    li   a3, 77
    li   gp, 6
    lw   a1, 0(s0)
    bne  a1, a3, fail

    // loaded value used by jalr
    la   t0, jump_here
    sw   t0, 12(s0)
    li   gp, 7
    lw   a1, 12(s0)
    jalr ra, 0(a1)
    j    fail
jump_here:

    // load into x0 does not change x0
    lw   x0, 0(s0)
    add  a1, x0, x0
    CHECK(8, a1, 0)

    // two loads back to back, then use both
    lw   a1, 0(s0)
    lw   a2, 4(s0)
    add  a3, a1, a2
    CHECK(9, a3, 0x300 + 77)

TEST_END
