// Must FAIL: returns 0 and prints the expected lines, plus one more.
#include "console.h"

int main(void)
{
    printf("line 1\n");
    printf("line 2\n");
    printf("one line too many\n");
    return 0;
}
