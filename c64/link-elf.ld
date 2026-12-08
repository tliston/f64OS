/* Linker script for c64.bin with an ELF toolchain (gcc on Linux).
 * The address must match C64-BASE in disk_files/c64/c64.f. */
ENTRY(f64_main)
SECTIONS
{
  . = 0x1000000;
  .text : {
    *(.entry)
    *(.text .text.*)
  }
  .rodata : {
    *(.rodata .rodata.*)
  }
  .data : {
    *(.data .data.*)
  }
  .bss : {
    __bss_start = .;
    *(.bss .bss.*) *(COMMON)
    . = ALIGN(16);
    __bss_end = .;
  }
  /DISCARD/ : {
    *(.comment) *(.eh_frame*) *(.note*) *(.debug*)
  }
}
