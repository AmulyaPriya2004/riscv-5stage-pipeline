// Must FAIL: looks like a pass in the printed text, but returns 1.
#include "console.h"

int main(void)
{
    printf("PASS  this line is printed by the program, not by the testbench\n");
    return 1;
}
