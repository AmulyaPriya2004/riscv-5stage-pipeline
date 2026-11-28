// Startup code for C programs.
//   1. set the stack pointer
//   2. clear .bss (the data memory starts with unknown values)
//   3. call main()
//   4. report the result to TOHOST: main returned 0 -> 1 (pass),
//      otherwise (value << 1) | 1, the same as the assembly tests

    .section .text.init
    .globl _start
_start:
    la   sp, __stack_top

    la   t0, __bss_start
    la   t1, __bss_end
clear_bss:
    bgeu t0, t1, call_main
    sw   zero, 0(t0)
    addi t0, t0, 4
    j    clear_bss

call_main:
    call main

    li   t0, 1
    beqz a0, report
    slli t0, a0, 1
    ori  t0, t0, 1
report:
    li   t1, 0xFFC
    sw   t0, 0(t1)
done:
    j    done
