// Minimal console output and helper functions (no standard library).

#include <stdarg.h>
#include "console.h"

void putchar_(char c)
{
    *CONSOLE = (unsigned int) c;
}

void puts_(const char *s)
{
    while (*s)
        putchar_(*s++);
    putchar_('\n');
}

static void print_unsigned(unsigned int value, unsigned int base)
{
    char digits[12];
    int  n = 0;

    do {
        unsigned int d = value % base;
        digits[n++] = (char) (d < 10 ? '0' + d : 'a' + d - 10);
        value /= base;
    } while (value != 0);

    while (n > 0)
        putchar_(digits[--n]);
}

void printf_(const char *fmt, ...)
{
    va_list args;
    va_start(args, fmt);

    for (; *fmt; fmt++) {
        if (*fmt != '%') {
            putchar_(*fmt);
            continue;
        }
        fmt++;
        switch (*fmt) {
        case 'd': {
            int v = va_arg(args, int);
            if (v < 0) {
                putchar_('-');
                print_unsigned(0u - (unsigned int) v, 10);
            } else {
                print_unsigned((unsigned int) v, 10);
            }
            break;
        }
        case 'u': print_unsigned(va_arg(args, unsigned int), 10); break;
        case 'x': print_unsigned(va_arg(args, unsigned int), 16); break;
        case 'c': putchar_((char) va_arg(args, int)); break;
        case 's': {
            const char *s = va_arg(args, const char *);
            while (*s)
                putchar_(*s++);
            break;
        }
        case '%': putchar_('%'); break;
        case '\0': fmt--; break;          // '%' at the very end
        default:  putchar_('%'); putchar_(*fmt); break;
        }
    }

    va_end(args);
}

// The compiler may call these on its own (for example to clear a local array).
void *memset(void *dst, int value, unsigned int n)
{
    unsigned char *d = dst;
    while (n--)
        *d++ = (unsigned char) value;
    return dst;
}

void *memcpy(void *dst, const void *src, unsigned int n)
{
    unsigned char       *d = dst;
    const unsigned char *s = src;
    while (n--)
        *d++ = *s++;
    return dst;
}
