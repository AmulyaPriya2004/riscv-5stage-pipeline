/*
 * Memory map used by all test programs.
 *
 *   .text at 0x0000  -> instruction memory (4 KB)
 *   .data at 0x2000  -> data memory
 *
 * The two memories are separate (Harvard). The data memory only decodes
 * address bits [11:2], so 0x2000 is data word 0. Addresses 0x000-0xFFF
 * used directly by the directed tests land in the same 4 KB.
 * 0xFFC (TOHOST) is reserved for the end-of-test store.
 */

OUTPUT_ARCH(riscv)
ENTRY(_start)

SECTIONS
{
  . = 0x0;
  .text : {
    *(.text.init)
    *(.text*)
  }

  . = 0x2000;
  .data : {
    *(.data*)
    *(.sdata*)
  }
}
