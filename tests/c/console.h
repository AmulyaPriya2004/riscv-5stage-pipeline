// Tiny "C library" for programs running on the core.
// Output goes to the simulation console: every store to CONSOLE prints one
// character in the simulator window.

#ifndef CONSOLE_H
#define CONSOLE_H

#define CONSOLE  ((volatile unsigned int *) 0x0FF8)

void putchar_(char c);
void puts_(const char *s);
void printf_(const char *fmt, ...);     // supports %d %u %x %c %s %%

void *memset(void *dst, int value, unsigned int n);
void *memcpy(void *dst, const void *src, unsigned int n);

// use the familiar names in the programs
#define putchar putchar_
#define puts    puts_
#define printf  printf_

#endif
