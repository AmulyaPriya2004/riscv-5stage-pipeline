// A C program that uses the things a compiler really generates:
// global data, .bss, string constants, multiply / divide (libgcc calls,
// RV32I has no M extension), recursion, structs, pointers, function
// pointers, a switch (jump table), signed / unsigned char and short.
//
// Every result is checked. main() returns the number of failed checks,
// so the test passes only if all of them are right.

#include "console.h"

static int failures = 0;

static void check(const char *name, int got, int expected)
{
    if (got == expected) {
        printf("  ok    %s = %d\n", name, got);
    } else {
        printf("  FAIL  %s = %d (expected %d)\n", name, got, expected);
        failures++;
    }
}

// ---------------------------------------------------------------- data

int          numbers[8] = {42, -7, 19, 0, 88, -31, 5, 64};    // .data
int          zeros[16];                                         // .bss
const char  *names[3]   = {"alpha", "beta", "gamma"};           // .rodata + .data

struct point {
    int   x;
    int   y;
    short tag;
    char  flag;
};

// global array + an index known only at run time: the fields are really
// loaded from and stored to memory (lw / lh / lbu / sw)
struct point points[2] = {{3, -4, -2, 'z'}, {0, 0, 0, 0}};
volatile int point_index = 0;

// ---------------------------------------------------------------- helpers

static int fib(int n)
{
    return n < 2 ? n : fib(n - 1) + fib(n - 2);
}

static void sort(int *a, int n)
{
    for (int i = 0; i < n - 1; i++)
        for (int j = 0; j < n - 1 - i; j++)
            if (a[j] > a[j + 1]) {
                int t    = a[j];
                a[j]     = a[j + 1];
                a[j + 1] = t;
            }
}

static int str_len(const char *s)
{
    int n = 0;
    while (s[n])
        n++;
    return n;
}

// noinline + values from volatile variables: the compiler cannot work out
// the results at compile time, so the program really does indirect calls
// and really uses the switch jump table (checked in the disassembly)
__attribute__((noinline)) static int add(int a, int b) { return a + b; }
__attribute__((noinline)) static int sub(int a, int b) { return a - b; }
__attribute__((noinline)) static int mul(int a, int b) { return a * b; }

int (*ops[3])(int, int) = {add, sub, mul};          // in .data, read at run time
volatile int op_index[3] = {0, 1, 2};
volatile int days[8]     = {0, 1, 2, 3, 4, 5, 6, 7};
volatile int calc_x      = 9;

__attribute__((noinline)) static int calc(int op, int x)
{
    // dense cases, each doing something different with x (only known at run
    // time): the compiler builds a jump table in .rodata (data memory) and
    // jumps through it with jr
    switch (op) {
    case 0: return x + 100;
    case 1: return x * 7;
    case 2: return x << 3;
    case 3: return x ^ 0x55;
    case 4: return x - 9;
    case 5: return x | 0x40;
    case 6: return (x >> 1) + 3;
    default: return -1;
    }
}

// ---------------------------------------------------------------- main

int main(void)
{
    printf("C test on the 5-stage RISC-V core\n");

    // multiply / divide / modulo (calls to __mulsi3, __divsi3, ...)
    volatile int a = 1234, b = -56;
    check("1234 * -56", a * b, -69104);
    check("1234 / -56", a / b, -22);
    check("1234 % -56", a % b, 2);
    volatile unsigned int big = 100000u, seven = 7u;   // run time values: really calls __udivsi3
    check("unsigned 100000 / 7", (int) (big / seven), 14285);

    // recursion
    check("fib(12)", fib(12), 144);

    // global data and sorting
    sort(numbers, 8);
    check("smallest", numbers[0], -31);
    check("largest", numbers[7], 88);
    int ordered = 1;
    for (int i = 0; i < 7; i++)
        if (numbers[i] > numbers[i + 1])
            ordered = 0;
    check("sorted", ordered, 1);

    // .bss must start at zero
    int sum = 0;
    for (int i = 0; i < 16; i++)
        sum += zeros[i];
    check("bss sum", sum, 0);

    // strings in .rodata
    check("strlen(names[2])", str_len(names[2]), 5);
    check("names[1][0]", names[1][0], 'b');

    // structs and pointers
    struct point *pp = &points[point_index];
    pp->x *= 10;
    check("p.x", pp->x, 30);
    check("p.y + p.tag", pp->y + pp->tag, -6);
    check("p.flag", pp->flag, 'z');

    // signed / unsigned char and short (lb, lbu, lh, lhu)
    volatile signed char   sc = -100;
    volatile unsigned char uc = 200;
    volatile short         ss = -30000;
    volatile unsigned short us = 60000;
    check("signed char", sc, -100);
    check("unsigned char", uc, 200);
    check("short", ss, -30000);
    check("unsigned short", us, 60000);

    // function pointers (indirect calls through a table)
    check("ops[0](7,5)", ops[op_index[0]](7, 5), 12);
    check("ops[1](7,5)", ops[op_index[1]](7, 5), 2);
    check("ops[2](7,5)", ops[op_index[2]](7, 5), 35);

    // switch with a jump table
    int s = 0;
    for (int d = 0; d < 8; d++)
        s += calc(days[d], calc_x);
    check("switch sum", s, 415);     // 109 + 63 + 72 + 92 + 0 + 73 + 7 - 1

    // shifts and bit operations
    volatile unsigned int x = 0xF0F00F0Fu;
    check("x >> 4", (int) (x >> 4), 0x0F0F00F0);
    check("(int)x >> 4", ((int) x) >> 4, (int) 0xFF0F00F0);
    check("x & 0xFF", (int) (x & 0xFF), 0x0F);

    if (failures == 0)
        printf("all checks passed\n");
    else
        printf("%d checks FAILED\n", failures);
    return failures;
}
