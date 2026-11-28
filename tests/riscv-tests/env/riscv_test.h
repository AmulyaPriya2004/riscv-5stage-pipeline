// Test environment for running the official riscv-tests (rv32ui) on this
// core. It replaces env/p/riscv_test.h, which needs CSRs, traps and ecall.
//
// Pass / fail is reported the same way as our own tests: a store to
// TOHOST (0xFFC) with 1 for pass, or (test number << 1) | 1 for fail.

#ifndef _ENV_PIPELINE_H
#define _ENV_PIPELINE_H

#define TOHOST 0xFFC

#define RVTEST_RV64U
#define RVTEST_RV32U

#define TESTNUM gp

#define RVTEST_CODE_BEGIN       \
        .section .text.init;    \
        .globl _start;          \
_start:

#define RVTEST_CODE_END         \
        j .

#define RVTEST_PASS             \
        li   t6, 1;             \
        li   t5, TOHOST;        \
        sw   t6, 0(t5);         \
        j    .

#define RVTEST_FAIL             \
        slli TESTNUM, TESTNUM, 1; \
        ori  TESTNUM, TESTNUM, 1; \
        li   t5, TOHOST;        \
        sw   TESTNUM, 0(t5);    \
        j    .

#define RVTEST_DATA_BEGIN       \
        .align 4; .global begin_signature; begin_signature:

#define RVTEST_DATA_END         \
        .align 4; .global end_signature; end_signature:

#endif
