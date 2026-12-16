.section .text.start
.global _start
_start:
    li sp, 0x0000FFF0
    call main
    ebreak
