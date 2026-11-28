// Recursive Fibonacci. Uses the stack, so lots of calls, returns,
// loads and stores close together.

#include "macros.h"

TEST_START

    li   sp, 0xF00
    li   a0, 10
    call fib
    CHECK(1, a0, 55)

    li   a0, 1
    call fib
    CHECK(2, a0, 1)

    li   a0, 12
    call fib
    CHECK(3, a0, 144)

    // stack pointer is back where it started
    CHECK(4, sp, 0xF00)

TEST_END

// a0 = fib(a0)
fib:
    li   t0, 2
    blt  a0, t0, fib_done       // fib(0) = 0, fib(1) = 1
    addi sp, sp, -12
    sw   ra, 8(sp)
    sw   a0, 4(sp)
    addi a0, a0, -1
    call fib                    // fib(n-1)
    sw   a0, 0(sp)
    lw   a0, 4(sp)
    addi a0, a0, -2
    call fib                    // fib(n-2)
    lw   t1, 0(sp)
    add  a0, a0, t1
    lw   ra, 8(sp)
    addi sp, sp, 12
fib_done:
    ret
