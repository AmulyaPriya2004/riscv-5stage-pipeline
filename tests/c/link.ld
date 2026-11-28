/*
 * Memory map for C programs.
 *
 *   .text            0x0000  instruction memory (4 KB)
 *   .data            0x2000  data memory: constants (.rodata), initialized data
 *   .bss             after .data, cleared by crt0.S
 *   stack            grows down from 0x2F00
 *   CONSOLE          0x0FF8  a store prints one character (simulation console)
 *   TOHOST           0x0FFC  a store ends the program
 *
 * Constants and strings go into the data memory, not next to the code:
 * instruction and data memory are separate, and loads only see data memory.
 * The data memory only decodes address bits [11:2], so 0x2000 is data word 0.
 */

OUTPUT_ARCH(riscv)
ENTRY(_start)

SECTIONS
{
  . = 0x0;
  .text : {
    *(.text.init)
    *(.text .text.*)
  }

  . = 0x2000;
  .data : {
    *(.rodata .rodata.* .srodata .srodata.*)
    *(.data .data.* .sdata .sdata.*)
    . = ALIGN(4);
  }

  .bss (NOLOAD) : {
    __bss_start = .;
    *(.sbss .sbss.* .bss .bss.* COMMON)
    . = ALIGN(4);
    __bss_end = .;
  }

  __stack_top = 0x2F00;

  ASSERT(SIZEOF(.text) <= 0x1000, "program too big for the 4 KB instruction memory")
  ASSERT(__bss_end <= 0x2C00, "data too big: less than 768 bytes left for the stack")
}
