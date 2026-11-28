// Helpers shared by all test programs.
//
// A test ends by storing one word to TOHOST. The testbench watches
// that address:
//     1              -> pass
//     (n << 1) | 1   -> check number n failed
//
// gp (x3) holds the number of the current check.
// t5 and t6 are used by these macros, so tests should not keep
// values in them.

#define TOHOST 0xFFC

#define TEST_START          \
    .section .text.init;    \
    .globl _start;          \
_start:

// compare a register against a constant
#define CHECK(n, reg, val)  \
    li   gp, n;             \
    li   t6, val;           \
    bne  reg, t6, fail

#define TEST_END            \
pass:                       \
    li   t6, 1;             \
    li   t5, TOHOST;        \
    sw   t6, 0(t5);         \
    j    .;                 \
fail:                       \
    slli t6, gp, 1;         \
    ori  t6, t6, 1;         \
    li   t5, TOHOST;        \
    sw   t6, 0(t5);         \
    j    .
