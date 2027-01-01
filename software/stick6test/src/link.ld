OUTPUT_FORMAT("elf32-m68k")
ENTRY(_start)
SECTIONS
{
  . = 0x000000;
  .text : { *(.text) *(.rodata*) }
  /DISCARD/ : { *(*) }
}
