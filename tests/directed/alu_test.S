// ALU instructions: register-register, register-immediate, lui, auipc.

#include "macros.h"

TEST_START

    // add / sub
    li   a0, 15
    li   a1, 27
    add  a2, a0, a1
    CHECK(1, a2, 42)
    sub  a2, a0, a1
    CHECK(2, a2, -12)

    // and / or / xor
    li   a0, 0x0F0F00FF
    li   a1, 0x00FF0F0F
    and  a2, a0, a1
    CHECK(3, a2, 0x000F000F)
    or   a2, a0, a1
    CHECK(4, a2, 0x0FFF0FFF)
    xor  a2, a0, a1
    CHECK(5, a2, 0x0FF00FF0)

    // shifts by register
    li   a0, 0x80000010
    li   a1, 4
    sll  a2, a0, a1
    CHECK(6, a2, 0x00000100)
    srl  a2, a0, a1
    CHECK(7, a2, 0x08000001)
    sra  a2, a0, a1
    CHECK(8, a2, 0xF8000001)
    li   a1, 36                 // only the low 5 bits count, so this is 4
    sll  a2, a0, a1
    CHECK(9, a2, 0x00000100)

    // set less than
    li   a0, -5
    li   a1, 3
    slt  a2, a0, a1
    CHECK(10, a2, 1)
    sltu a2, a0, a1
    CHECK(11, a2, 0)
    slt  a2, a1, a0
    CHECK(12, a2, 0)
    sltu a2, a1, a0
    CHECK(13, a2, 1)

    // immediates
    li   a0, 100
    addi a2, a0, -150
    CHECK(14, a2, -50)
    andi a2, a0, 0x6C
    CHECK(15, a2, 0x64)
    ori  a2, a0, 0x3
    CHECK(16, a2, 0x67)
    xori a2, a0, -1
    CHECK(17, a2, -101)
    slti a2, a0, 101
    CHECK(18, a2, 1)
    slti a2, a0, 100
    CHECK(19, a2, 0)
    sltiu a2, a0, -1            // 100 < 0xFFFFFFFF
    CHECK(20, a2, 1)

    li   a0, 0x80000010
    slli a2, a0, 1
    CHECK(21, a2, 0x00000020)
    srli a2, a0, 4
    CHECK(22, a2, 0x08000001)
    srai a2, a0, 4
    CHECK(23, a2, 0xF8000001)

    // lui / auipc
    lui  a2, 0x12345
    CHECK(24, a2, 0x12345000)

here:
    auipc a2, 0
    la   a3, here
    li   gp, 25
    bne  a2, a3, fail

here2:
    auipc a2, 1
    la   a3, here2
    sub  a2, a2, a3
    CHECK(26, a2, 0x1000)

    // writes to x0 are ignored
    addi x0, x0, 5
    CHECK(27, x0, 0)

TEST_END
