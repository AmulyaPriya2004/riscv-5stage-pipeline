// Bubble sort of 8 signed words in data memory.

#include "macros.h"

TEST_START

    li   s0, 0x100              // array base
    li   s1, 8                  // number of elements

    li   t0, 5
    sw   t0, 0(s0)
    li   t0, -2
    sw   t0, 4(s0)
    li   t0, 9
    sw   t0, 8(s0)
    li   t0, 0
    sw   t0, 12(s0)
    li   t0, 3
    sw   t0, 16(s0)
    li   t0, 7
    sw   t0, 20(s0)
    li   t0, -8
    sw   t0, 24(s0)
    li   t0, 1
    sw   t0, 28(s0)

    li   t0, 0                  // i
outer:
    li   t1, 0                  // j
    sub  t2, s1, t0
    addi t2, t2, -1             // inner loop runs n - i - 1 times
inner:
    bge  t1, t2, inner_done
    slli t3, t1, 2
    add  t3, s0, t3
    lw   a0, 0(t3)
    lw   a1, 4(t3)
    ble  a0, a1, no_swap
    sw   a1, 0(t3)
    sw   a0, 4(t3)
no_swap:
    addi t1, t1, 1
    j    inner
inner_done:
    addi t0, t0, 1
    blt  t0, s1, outer

    // expected: -8 -2 0 1 3 5 7 9
    lw   a0, 0(s0)
    CHECK(1, a0, -8)
    lw   a0, 4(s0)
    CHECK(2, a0, -2)
    lw   a0, 8(s0)
    CHECK(3, a0, 0)
    lw   a0, 12(s0)
    CHECK(4, a0, 1)
    lw   a0, 16(s0)
    CHECK(5, a0, 3)
    lw   a0, 20(s0)
    CHECK(6, a0, 5)
    lw   a0, 24(s0)
    CHECK(7, a0, 7)
    lw   a0, 28(s0)
    CHECK(8, a0, 9)

TEST_END
