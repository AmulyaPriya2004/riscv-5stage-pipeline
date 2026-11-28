// Must FAIL: stores the pass value to TOHOST with sb (one byte) instead of sw.

    .section .text.init
    .globl _start
_start:
    li   t6, 1
    li   t5, 0xFFC
    sb   t6, 0(t5)
    j    .
