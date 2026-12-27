OUTPUT_ARCH(aarch64)
ENTRY(qjs_guest)
SECTIONS {
  . = 0x01000000;
  .text : ALIGN(4096) { *(.text .text.*) }
  .rodata : ALIGN(4096) { *(.rodata .rodata.*) }
  . = 0x03000000;
  .data : ALIGN(4096) { *(.data.rel.ro .data.rel.ro.*) *(.data .data.*) *(.got .got.*) }
  .bss (NOLOAD) : ALIGN(4096) { *(.bss .bss.*) *(COMMON) }
  .heap 0x04000000 (NOLOAD) : {
    __heap_base = .;
    . += 0x02000000;
    __heap_end = .;
  }
  /DISCARD/ : { *(.comment) *(.eh_frame .eh_frame_hdr) *(.note.*) }
}
