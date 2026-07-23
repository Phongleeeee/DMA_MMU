/* Minimal RV32I demonstration firmware for dma_mmu_picorv32_soc.
 *
 * It prints 'S', creates two identity-mapped IOMMU pages, initializes four
 * source words, runs a 16-byte memory-to-memory DMA burst, checks the copied
 * words, and prints 'P' (pass) or 'F' (fail) through the UART register.
 */

    .section .text
    .globl _start
_start:
    lui   x1, 0x20000          /* UART base 0x2000_0000 */
    addi  x2, x0, 4
    sw    x2, 0(x1)            /* UART divider */
    addi  x2, x0, 'S'
    sw    x2, 4(x1)

    lui   x4, 0x4              /* source 0x4000 */
    lui   x5, 0x5              /* destination 0x5000 */
    lui   x7, 0x11111
    addi  x7, x7, 0x111
    sw    x7, 0(x4)
    lui   x7, 0x22222
    addi  x7, x7, 0x222
    sw    x7, 4(x4)
    lui   x7, 0x33333
    addi  x7, x7, 0x333
    sw    x7, 8(x4)
    lui   x7, 0x44444
    addi  x7, x7, 0x444
    sw    x7, 12(x4)

    lui   x3, 0x10000          /* DMA/IOMMU base 0x1000_0000 */

    /* PT[4]: VPN 4 -> PPN 4, valid/read/write */
    addi  x2, x0, 4
    sw    x2, 0x20(x3)
    sw    x2, 0x24(x3)
    sw    x2, 0x28(x3)
    addi  x2, x0, 7
    sw    x2, 0x2c(x3)

    /* PT[5]: VPN 5 -> PPN 5, valid/read/write */
    addi  x2, x0, 5
    sw    x2, 0x20(x3)
    sw    x2, 0x24(x3)
    sw    x2, 0x28(x3)
    addi  x2, x0, 7
    sw    x2, 0x2c(x3)

    sw    x4, 0x08(x3)         /* source VA */
    sw    x5, 0x0c(x3)         /* destination VA */
    addi  x2, x0, 16
    sw    x2, 0x10(x3)         /* 16 bytes */
    addi  x2, x0, 0x400
    sw    x2, 0x14(x3)         /* burst_words=4, Burst, M2M */
    addi  x2, x0, 1
    sw    x2, 0x00(x3)         /* start */

poll_done:
    lw    x6, 0x04(x3)
    andi  x6, x6, 2            /* STATUS.done */
    beq   x6, x0, poll_done

    lw    x6, 0(x5)
    lui   x7, 0x11111
    addi  x7, x7, 0x111
    bne   x6, x7, fail
    lw    x6, 4(x5)
    lui   x7, 0x22222
    addi  x7, x7, 0x222
    bne   x6, x7, fail
    lw    x6, 8(x5)
    lui   x7, 0x33333
    addi  x7, x7, 0x333
    bne   x6, x7, fail
    lw    x6, 12(x5)
    lui   x7, 0x44444
    addi  x7, x7, 0x444
    bne   x6, x7, fail

pass:
    addi  x2, x0, 'P'
    sw    x2, 4(x1)
pass_loop:
    j pass_loop

fail:
    addi  x2, x0, 'F'
    sw    x2, 4(x1)
fail_loop:
    j fail_loop

