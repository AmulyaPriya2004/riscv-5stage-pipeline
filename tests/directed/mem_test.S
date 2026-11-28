// Byte, half and word loads/stores at all offsets.

#include "macros.h"

TEST_START

    li   s0, 0x400
    li   a0, 0x8899AABB
    sw   a0, 0(s0)

    // byte loads
    lb   a1, 0(s0)
    CHECK(1, a1, 0xFFFFFFBB)
    lbu  a1, 0(s0)
    CHECK(2, a1, 0xBB)
    lb   a1, 1(s0)
    CHECK(3, a1, 0xFFFFFFAA)
    lbu  a1, 2(s0)
    CHECK(4, a1, 0x99)
    lb   a1, 3(s0)
    CHECK(5, a1, 0xFFFFFF88)

    // half loads
    lh   a1, 0(s0)
    CHECK(6, a1, 0xFFFFAABB)
    lhu  a1, 2(s0)
    CHECK(7, a1, 0x8899)
    lh   a1, 2(s0)
    CHECK(8, a1, 0xFFFF8899)

    // positive values are not sign extended
    li   a0, 0x12345678
    sw   a0, 4(s0)
    lb   a1, 4(s0)
    CHECK(9, a1, 0x78)
    lh   a1, 6(s0)
    CHECK(10, a1, 0x1234)

    // byte stores
    sw   zero, 8(s0)
    li   a0, 0x11
    sb   a0, 8(s0)
    li   a0, 0x22
    sb   a0, 9(s0)
    li   a0, 0x33
    sb   a0, 10(s0)
    li   a0, 0x44
    sb   a0, 11(s0)
    lw   a1, 8(s0)
    CHECK(11, a1, 0x44332211)

    // half stores
    li   a0, 0xABCD
    sh   a0, 12(s0)
    li   a0, 0x5678
    sh   a0, 14(s0)
    lw   a1, 12(s0)
    CHECK(12, a1, 0x5678ABCD)

    // partial stores leave the other bytes alone
    li   a0, -1
    sw   a0, 16(s0)
    sb   zero, 17(s0)
    lw   a1, 16(s0)
    CHECK(13, a1, 0xFFFF00FF)
    sh   zero, 18(s0)
    lw   a1, 16(s0)
    CHECK(14, a1, 0x000000FF)

    // negative offset
    addi s1, s0, 32
    li   a0, 0x7777
    sw   a0, -4(s1)
    lw   a1, 28(s0)
    CHECK(15, a1, 0x7777)

TEST_END
