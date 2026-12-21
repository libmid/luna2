.section .text.init
.globl _start
_start:
    la sp, _stack_top
    la t0, __bss_start
    la t1, __bss_end
clear_bss:
    bgeu t0, t1, bss_done
    sw zero, 0(t0)
    addi t0, t0, 4
    j clear_bss
bss_done:
    call main
    li t0, 0x10000000
wait_tx:
    lw t1, 4(t0)
    andi t1, t1, 1
    bnez t1, wait_tx
    li t1, 4
    sw t1, 0(t0)
halt:
    wfi
    j halt
