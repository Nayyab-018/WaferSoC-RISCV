ENTRY(_start)
MEMORY {
    SRAM (rwx) : ORIGIN = 0x00000000, LENGTH = 64K
}
SECTIONS {
    .text : { *(.text.start) *(.text*) } > SRAM
    .rodata : { *(.rodata*) } > SRAM
    .data : { *(.data*) } > SRAM
    .bss : { *(.bss*) *(COMMON) } > SRAM
}
