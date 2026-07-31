/* PicoRV32 firmware regression for the complete DMA/IOMMU SoC.
 *
 * The CPU programs the IOMMU and exercises the complete 3 x 3 DMA matrix:
 *   D01  memory -> memory      Burst
 *   D02  memory -> memory      Cycle-Stealing
 *   D03  memory -> memory      Transparent
 *   D04  UART   -> memory      Burst
 *   D05  UART   -> memory      Cycle-Stealing
 *   D06  UART   -> memory      Transparent
 *   D07  memory -> UART        Burst
 *   D08  memory -> UART        Cycle-Stealing
 *   D09  memory -> UART        Transparent
 *
 * No test result is precomputed.  The firmware starts each real DMA command,
 * polls the hardware status, rejects any fault, and compares memory results.
 * The self-checking testbench supplies/observes actual 8N1 UART traffic.
 *
 * UART verification protocol:
 *   S           firmware started
 *   M           CPU-side MMU translated VA 0x8000 to physical RAM 0x3000
 *   1..3        D01..D03 completed and memory comparison passed
 *   A/B/C       request UART input for D04/D05/D06
 *   4..6        D04..D06 completed and memory comparison passed
 *   X/Y/Z       UART output payload for D07/D08/D09 follows
 *   7..9        D07..D09 completed without a DMA/IOMMU fault
 *   Q           CPU filled and executed the eight-entry descriptor FIFO
 *   R           request autonomous UART input (no CPU DMA START)
 *   V           autonomous peripheral request was CPU-granted and verified
 *   P           all nine firmware-driven tests passed
 *   F           firmware detected a fault or a data mismatch
 */

    .section .text
    .globl _start
_start:
    /* Permanent base registers. */
    lui   x1, 0x20000          /* UART base       = 0x2000_0000 */
    lui   x3, 0x10000          /* DMA/IOMMU base  = 0x1000_0000 */
    lui   x4, 0x4              /* M2M source page = 0x0000_4000 */
    lui   x5, 0x5              /* M2M output page = 0x0000_5000 */
    lui   x8, 0x6              /* S2M output page = 0x0000_6000 */
    lui   x9, 0x7              /* M2S source page = 0x0000_7000 */

    addi  x2, x0, 4
    sw    x2, 0(x1)            /* Fast simulation UART divider. */
    addi  x2, x0, 'S'
    sw    x2, 4(x1)

    /* -------------------------------------------------------------- */
    /* Configure the CPU-side MMU.  MMIO at 0x1/0x2/0x3... bypasses   */
    /* translation, while PicoRV32 code/data in low RAM use the table. */
    /* -------------------------------------------------------------- */
    lui   x12, 0x30000         /* CPU MMU register base. */

    /* PT[0]: code page, identity mapped, valid/read/execute. */
    sw    x0, 0x00(x12)
    sw    x0, 0x04(x12)
    sw    x0, 0x08(x12)
    addi  x2, x0, 11
    sw    x2, 0x0c(x12)

    /* PT[15]: stack page, identity mapped, valid/read/write. */
    addi  x2, x0, 15
    sw    x2, 0x00(x12)
    sw    x2, 0x04(x12)
    sw    x2, 0x08(x12)
    addi  x2, x0, 7
    sw    x2, 0x0c(x12)

    /* PT[4..7]: existing DMA test buffers, identity mapped R/W. */
    addi  x10, x0, 4
cpu_mmu_identity_loop:
    sw    x10, 0x00(x12)
    sw    x10, 0x04(x12)
    sw    x10, 0x08(x12)
    addi  x2, x0, 7
    sw    x2, 0x0c(x12)
    addi  x10, x10, 1
    addi  x11, x0, 8
    bne   x10, x11, cpu_mmu_identity_loop

    /* PT[8]: non-identity mapping, virtual page 8 -> physical page 3. */
    addi  x2, x0, 8
    sw    x2, 0x00(x12)
    sw    x2, 0x04(x12)
    addi  x2, x0, 3
    sw    x2, 0x08(x12)
    addi  x2, x0, 7
    sw    x2, 0x0c(x12)

    addi  x2, x0, 3           /* Invalidate TLB and clear counters. */
    sw    x2, 0x10(x12)
    addi  x2, x0, 1
    sw    x2, 0x14(x12)        /* Enable CPU translation. */

    lui   x10, 0x8             /* CPU virtual address 0x0000_8000. */
    li    x7, 0xc0dec0de
    sw    x7, 0(x10)
    lw    x6, 0(x10)
    bne   x6, x7, fail
    lw    x6, 0x18(x12)
    andi  x6, x6, 3            /* enabled=1, fault_pending=0. */
    addi  x7, x0, 1
    bne   x6, x7, fail
    lw    x6, 0x24(x12)        /* At least one TLB miss must occur. */
    beq   x6, x0, fail
    addi  x2, x0, 'M'
    sw    x2, 4(x1)

    /* -------------------------------------------------------------- */
    /* Independent source patterns for D01, D02 and D03.              */
    /* -------------------------------------------------------------- */
    li    x7, 0x11111111
    sw    x7, 0x00(x4)
    li    x7, 0x22222222
    sw    x7, 0x04(x4)
    li    x7, 0x33333333
    sw    x7, 0x08(x4)
    li    x7, 0x44444444
    sw    x7, 0x0c(x4)

    li    x7, 0x12121212
    sw    x7, 0x20(x4)
    li    x7, 0x23232323
    sw    x7, 0x24(x4)

    li    x7, 0x34343434
    sw    x7, 0x40(x4)
    li    x7, 0x45454545
    sw    x7, 0x44(x4)

    /* Independent memory-to-UART byte patterns for D07, D08 and D09.
     * The UART adapter emits the least-significant byte first.
     */
    li    x7, 0x13121110       /* D07 bytes 10 11 12 13 */
    sw    x7, 0x00(x9)
    li    x7, 0x17161514       /* D07 bytes 14 15 16 17 */
    sw    x7, 0x04(x9)
    li    x7, 0x23222120       /* D08 bytes 20 21 22 23 */
    sw    x7, 0x20(x9)
    li    x7, 0x27262524       /* D08 bytes 24 25 26 27 */
    sw    x7, 0x24(x9)
    li    x7, 0x33323130       /* D09 bytes 30 31 32 33 */
    sw    x7, 0x40(x9)
    li    x7, 0x37363534       /* D09 bytes 34 35 36 37 */
    sw    x7, 0x44(x9)

    /* Clear every destination so stale RAM cannot make a test pass. */
    sw    x0, 0x00(x5)
    sw    x0, 0x04(x5)
    sw    x0, 0x08(x5)
    sw    x0, 0x0c(x5)
    sw    x0, 0x20(x5)
    sw    x0, 0x24(x5)
    sw    x0, 0x40(x5)
    sw    x0, 0x44(x5)
    sw    x0, 0x00(x8)
    sw    x0, 0x04(x8)
    sw    x0, 0x20(x8)
    sw    x0, 0x24(x8)
    sw    x0, 0x40(x8)
    sw    x0, 0x44(x8)

    /* Four identity-mapped software page-table entries. */
    /* PT[4]: M2M source, valid/read/write. */
    addi  x2, x0, 4
    sw    x2, 0x20(x3)
    sw    x2, 0x24(x3)
    sw    x2, 0x28(x3)
    addi  x2, x0, 7
    sw    x2, 0x2c(x3)

    /* PT[5]: M2M destination, valid/read/write. */
    addi  x2, x0, 5
    sw    x2, 0x20(x3)
    sw    x2, 0x24(x3)
    sw    x2, 0x28(x3)
    addi  x2, x0, 7
    sw    x2, 0x2c(x3)

    /* PT[6]: S2M destination, valid/write only. */
    addi  x2, x0, 6
    sw    x2, 0x20(x3)
    sw    x2, 0x24(x3)
    sw    x2, 0x28(x3)
    addi  x2, x0, 5
    sw    x2, 0x2c(x3)

    /* PT[7]: M2S source, valid/read only. */
    addi  x2, x0, 7
    sw    x2, 0x20(x3)
    sw    x2, 0x24(x3)
    sw    x2, 0x28(x3)
    addi  x2, x0, 3
    sw    x2, 0x2c(x3)

    /* CPU START/PUSH is itself the authorization for CPU-originated work.
     * Autonomous peripheral requests remain disabled until test P01 below.
     */
    sw    x0, 0x70(x3)

    /* ============================================================== */
    /* D01: memory -> memory, Burst.                                  */
    /* ============================================================== */
    addi  x2, x0, 2
    sw    x2, 0x00(x3)         /* Clear sticky done/fault. */
    sw    x4, 0x08(x3)
    sw    x5, 0x0c(x3)
    addi  x2, x0, 16
    sw    x2, 0x10(x3)
    addi  x2, x0, 0x400
    sw    x2, 0x14(x3)         /* burst_words=4, mode=0, type=0. */
    addi  x2, x0, 1
    sw    x2, 0x00(x3)
    jal   x31, poll_dma

    lw    x6, 0x00(x5)
    li    x7, 0x11111111
    bne   x6, x7, fail
    lw    x6, 0x04(x5)
    li    x7, 0x22222222
    bne   x6, x7, fail
    lw    x6, 0x08(x5)
    li    x7, 0x33333333
    bne   x6, x7, fail
    lw    x6, 0x0c(x5)
    li    x7, 0x44444444
    bne   x6, x7, fail
    addi  x2, x0, '1'
    sw    x2, 4(x1)

    /* ============================================================== */
    /* D02: memory -> memory, Cycle-Stealing.                         */
    /* ============================================================== */
    addi  x2, x0, 2
    sw    x2, 0x00(x3)
    addi  x10, x4, 0x20
    addi  x11, x5, 0x20
    sw    x10, 0x08(x3)
    sw    x11, 0x0c(x3)
    addi  x2, x0, 8
    sw    x2, 0x10(x3)
    li    x2, 0x104            /* burst_words=1, mode=1, type=0. */
    sw    x2, 0x14(x3)
    addi  x2, x0, 1
    sw    x2, 0x00(x3)
    jal   x31, poll_dma

    lw    x6, 0x20(x5)
    li    x7, 0x12121212
    bne   x6, x7, fail
    lw    x6, 0x24(x5)
    li    x7, 0x23232323
    bne   x6, x7, fail
    addi  x2, x0, '2'
    sw    x2, 4(x1)

    /* ============================================================== */
    /* D03: memory -> memory, Transparent.                            */
    /* ============================================================== */
    addi  x2, x0, 2
    sw    x2, 0x00(x3)
    addi  x10, x4, 0x40
    addi  x11, x5, 0x40
    sw    x10, 0x08(x3)
    sw    x11, 0x0c(x3)
    addi  x2, x0, 8
    sw    x2, 0x10(x3)
    li    x2, 0x108            /* burst_words=1, mode=2, type=0. */
    sw    x2, 0x14(x3)
    addi  x2, x0, 1
    sw    x2, 0x00(x3)
    jal   x31, poll_dma

    lw    x6, 0x40(x5)
    li    x7, 0x34343434
    bne   x6, x7, fail
    lw    x6, 0x44(x5)
    li    x7, 0x45454545
    bne   x6, x7, fail
    addi  x2, x0, '3'
    sw    x2, 4(x1)

    /* ============================================================== */
    /* D04: UART/peripheral -> memory, Burst.                         */
    /* ============================================================== */
    addi  x2, x0, 2
    sw    x2, 0x00(x3)
    sw    x0, 0x08(x3)         /* Source address unused for S2M. */
    sw    x8, 0x0c(x3)
    addi  x2, x0, 8
    sw    x2, 0x10(x3)
    li    x2, 0x201            /* burst_words=2, mode=0, type=1. */
    sw    x2, 0x14(x3)
    addi  x2, x0, 1
    sw    x2, 0x00(x3)
    addi  x2, x0, 'A'          /* Request physical UART bytes A0..A7. */
    sw    x2, 4(x1)
    jal   x31, poll_dma

    lw    x6, 0x00(x8)
    li    x7, 0xA3A2A1A0
    bne   x6, x7, fail
    lw    x6, 0x04(x8)
    li    x7, 0xA7A6A5A4
    bne   x6, x7, fail
    addi  x2, x0, '4'
    sw    x2, 4(x1)

    /* ============================================================== */
    /* D05: UART/peripheral -> memory, Cycle-Stealing.                */
    /* ============================================================== */
    addi  x2, x0, 2
    sw    x2, 0x00(x3)
    addi  x11, x8, 0x20
    sw    x0, 0x08(x3)
    sw    x11, 0x0c(x3)
    addi  x2, x0, 8
    sw    x2, 0x10(x3)
    li    x2, 0x105            /* burst_words=1, mode=1, type=1. */
    sw    x2, 0x14(x3)
    addi  x2, x0, 1
    sw    x2, 0x00(x3)
    addi  x2, x0, 'B'          /* Request physical UART bytes B0..B7. */
    sw    x2, 4(x1)
    jal   x31, poll_dma

    lw    x6, 0x20(x8)
    li    x7, 0xB3B2B1B0
    bne   x6, x7, fail
    lw    x6, 0x24(x8)
    li    x7, 0xB7B6B5B4
    bne   x6, x7, fail
    addi  x2, x0, '5'
    sw    x2, 4(x1)

    /* ============================================================== */
    /* D06: UART/peripheral -> memory, Transparent.                   */
    /* ============================================================== */
    addi  x2, x0, 2
    sw    x2, 0x00(x3)
    addi  x11, x8, 0x40
    sw    x0, 0x08(x3)
    sw    x11, 0x0c(x3)
    addi  x2, x0, 8
    sw    x2, 0x10(x3)
    li    x2, 0x109            /* burst_words=1, mode=2, type=1. */
    sw    x2, 0x14(x3)
    addi  x2, x0, 1
    sw    x2, 0x00(x3)
    addi  x2, x0, 'C'          /* Request physical UART bytes C0..C7. */
    sw    x2, 4(x1)
    jal   x31, poll_dma

    lw    x6, 0x40(x8)
    li    x7, 0xC3C2C1C0
    bne   x6, x7, fail
    lw    x6, 0x44(x8)
    li    x7, 0xC7C6C5C4
    bne   x6, x7, fail
    addi  x2, x0, '6'
    sw    x2, 4(x1)

    /* ============================================================== */
    /* D07: memory -> UART/peripheral, Burst.                         */
    /* ============================================================== */
    addi  x2, x0, 2
    sw    x2, 0x00(x3)
    sw    x9, 0x08(x3)
    sw    x0, 0x0c(x3)
    addi  x2, x0, 8
    sw    x2, 0x10(x3)
    li    x2, 0x202            /* burst_words=2, mode=0, type=2. */
    sw    x2, 0x14(x3)
    addi  x2, x0, 'X'          /* D07 output payload follows. */
    sw    x2, 4(x1)
    addi  x2, x0, 1
    sw    x2, 0x00(x3)
    jal   x31, poll_dma
    jal   x31, wait_uart_drain
    addi  x2, x0, '7'
    sw    x2, 4(x1)

    /* ============================================================== */
    /* D08: memory -> UART/peripheral, Cycle-Stealing.                */
    /* ============================================================== */
    addi  x2, x0, 2
    sw    x2, 0x00(x3)
    addi  x10, x9, 0x20
    sw    x10, 0x08(x3)
    sw    x0, 0x0c(x3)
    addi  x2, x0, 8
    sw    x2, 0x10(x3)
    li    x2, 0x106            /* burst_words=1, mode=1, type=2. */
    sw    x2, 0x14(x3)
    addi  x2, x0, 'Y'          /* D08 output payload follows. */
    sw    x2, 4(x1)
    addi  x2, x0, 1
    sw    x2, 0x00(x3)
    jal   x31, poll_dma
    jal   x31, wait_uart_drain
    addi  x2, x0, '8'
    sw    x2, 4(x1)

    /* ============================================================== */
    /* D09: memory -> UART/peripheral, Transparent.                   */
    /* ============================================================== */
    addi  x2, x0, 2
    sw    x2, 0x00(x3)
    addi  x10, x9, 0x40
    sw    x10, 0x08(x3)
    sw    x0, 0x0c(x3)
    addi  x2, x0, 8
    sw    x2, 0x10(x3)
    li    x2, 0x10A            /* burst_words=1, mode=2, type=2. */
    sw    x2, 0x14(x3)
    addi  x2, x0, 'Z'          /* D09 output payload follows. */
    sw    x2, 4(x1)
    addi  x2, x0, 1
    sw    x2, 0x00(x3)
    jal   x31, poll_dma
    jal   x31, wait_uart_drain
    addi  x2, x0, '9'
    sw    x2, 4(x1)

    /* ============================================================== */
    /* Q01: CPU submits eight non-contiguous M2M descriptors at once. */
    /* ============================================================== */
    /* Initialize eight scattered source/destination words. */
    addi  x10, x4, 0x100
    addi  x11, x5, 0x200
    addi  x12, x0, 8
    li    x13, 0x51000000
queue_init_loop:
    sw    x13, 0(x10)
    sw    x0, 0(x11)
    addi  x10, x10, 0x20
    addi  x11, x11, 0x20
    addi  x13, x13, 1
    addi  x12, x12, -1
    bne   x12, x0, queue_init_loop

    /* Pause dispatch, then fill all eight FIFO entries. */
    addi  x2, x0, 2
    sw    x2, 0x00(x3)         /* Clear legacy sticky status; IRQ disabled. */
    addi  x2, x0, 8
    sw    x2, 0x58(x3)         /* DESC_COMMAND.PAUSE. */
    addi  x10, x4, 0x100
    addi  x11, x5, 0x200
    addi  x12, x0, 8
    addi  x13, x0, 0x40        /* Descriptor IDs 0x40..0x47. */
queue_submit_loop:
    sw    x10, 0x40(x3)        /* Staged source VA. */
    sw    x11, 0x44(x3)        /* Staged destination VA. */
    addi  x2, x0, 4
    sw    x2, 0x48(x3)         /* One 32-bit word. */
    li    x2, 0x400
    sw    x2, 0x4c(x3)         /* M2M, Burst, burst_words=4. */
    slli  x14, x13, 8
    sw    x14, 0x50(x3)        /* ID, per-descriptor IRQ disabled. */
    sw    x0, 0x54(x3)         /* Reserved linked-list next pointer. */
    addi  x2, x0, 1
    sw    x2, 0x58(x3)         /* DESC_COMMAND.PUSH. */
    addi  x10, x10, 0x20
    addi  x11, x11, 0x20
    addi  x13, x13, 1
    addi  x12, x12, -1
    bne   x12, x0, queue_submit_loop

    addi  x2, x0, 4
    sw    x2, 0x58(x3)         /* DESC_COMMAND.RESUME. */

queue_wait_complete:
    lw    x6, 0x5c(x3)
    srli  x7, x6, 16
    andi  x7, x7, 0xf
    addi  x2, x0, 8
    bne   x7, x2, queue_wait_complete

    /* Check that every scattered destination contains real DMA data. */
    addi  x10, x4, 0x100
    addi  x11, x5, 0x200
    addi  x12, x0, 8
queue_verify_data:
    lw    x6, 0(x10)
    lw    x7, 0(x11)
    bne   x6, x7, fail
    addi  x10, x10, 0x20
    addi  x11, x11, 0x20
    addi  x12, x12, -1
    bne   x12, x0, queue_verify_data

    /* Completion FIFO must preserve descriptor order, DONE, and byte count. */
    addi  x12, x0, 8
    addi  x13, x0, 0x40
queue_verify_completion:
    lw    x6, 0x60(x3)
    srli  x7, x6, 24
    bne   x7, x13, fail
    andi  x7, x6, 7
    addi  x2, x0, 3           /* VALID=1, DONE=1, FAULT=0. */
    bne   x7, x2, fail
    lw    x6, 0x64(x3)
    addi  x2, x0, 4
    bne   x6, x2, fail
    addi  x2, x0, 1
    sw    x2, 0x68(x3)         /* Pop the checked completion. */
    addi  x13, x13, 1
    addi  x12, x12, -1
    bne   x12, x0, queue_verify_completion

    lw    x6, 0x6c(x3)
    addi  x2, x0, 8
    bne   x6, x2, fail
    addi  x2, x0, 'Q'
    sw    x2, 4(x1)

    /* ============================================================== */
    /* P01: UART autonomously requests DMA without CPU writing START.  */
    /* ============================================================== */
    sw    x0, 0x60(x8)
    sw    x0, 0x64(x8)
    addi  x2, x0, 6
    sw    x2, 0x00(x3)         /* Clear status and enable DMA IRQ. */
    sw    x0, 0x08(x3)         /* Source unused for S2M. */
    addi  x11, x8, 0x60
    sw    x11, 0x0c(x3)
    addi  x2, x0, 8
    sw    x2, 0x10(x3)
    li    x2, 0x201            /* S2M, Burst, two words. */
    sw    x2, 0x14(x3)
    addi  x2, x0, 3
    sw    x2, 0x70(x3)         /* bit0=Grant/Deny, bit1=auto trigger. */
    addi  x2, x0, 'R'
    sw    x2, 4(x1)            /* Testbench sends UART bytes E0..E7. */
    jal   x31, authorize_dma    /* Grant only the real peripheral request. */
    jal   x31, poll_dma
    sw    x0, 0x70(x3)         /* Disable auto trigger after this frame. */

    lw    x6, 0x60(x8)
    li    x7, 0xE3E2E1E0
    bne   x6, x7, fail
    lw    x6, 0x64(x8)
    li    x7, 0xE7E6E5E4
    bne   x6, x7, fail
    addi  x2, x0, 'V'
    sw    x2, 4(x1)

pass:
    addi  x2, x0, 'P'
    sw    x2, 4(x1)
pass_loop:
    j pass_loop

/* CPU-side access policy for a pending DMA request.
 *
 * Only a peripheral-originated request is captured before IOMMU lookup,
 * AXI4, RAM, or UART activity.  The demo policy grants only the memory map
 * programmed above:
 *   type 0 M2M: source page 4, destination page 5
 *   type 1 S2M: destination page 6
 *   type 2 M2S: source page 7
 * It also rejects zero length and reserved mode/type values.  The IOMMU
 * remains the second protection layer and checks mapping, page boundary,
 * and read/write permission after this CPU grant.
 */
authorize_dma:
authorize_wait_request:
    lw    x6, 0x74(x3)         /* ACCESS_STATUS */
    andi  x7, x6, 1
    beq   x7, x0, authorize_wait_request

    srli  x7, x6, 16           /* Must be an autonomous peripheral request. */
    andi  x7, x7, 1
    beq   x7, x0, authorize_reject

    lw    x7, 0x84(x3)         /* ACCESS_LEN */
    beq   x7, x0, authorize_reject

    srli  x7, x6, 6            /* mode = status[7:6] */
    andi  x7, x7, 3
    addi  x2, x0, 3
    beq   x7, x2, authorize_reject

    srli  x7, x6, 4            /* type = status[5:4] */
    andi  x7, x7, 3
    beq   x7, x0, authorize_m2m
    addi  x2, x0, 1
    beq   x7, x2, authorize_s2m
    addi  x2, x0, 2
    beq   x7, x2, authorize_m2s
    j     authorize_reject

authorize_m2m:
    lw    x6, 0x7c(x3)         /* ACCESS_SRC */
    srli  x6, x6, 12
    addi  x2, x0, 4
    bne   x6, x2, authorize_reject
    lw    x6, 0x80(x3)         /* ACCESS_DST */
    srli  x6, x6, 12
    addi  x2, x0, 5
    bne   x6, x2, authorize_reject
    j     authorize_grant

authorize_s2m:
    lw    x6, 0x80(x3)
    srli  x6, x6, 12
    addi  x2, x0, 6
    bne   x6, x2, authorize_reject
    j     authorize_grant

authorize_m2s:
    lw    x6, 0x7c(x3)
    srli  x6, x6, 12
    addi  x2, x0, 7
    bne   x6, x2, authorize_reject

authorize_grant:
    addi  x2, x0, 1
    sw    x2, 0x78(x3)         /* ACCESS_CMD.grant */
    jalr  x0, 0(x31)

authorize_reject:
    addi  x2, x0, 2
    sw    x2, 0x78(x3)         /* ACCESS_CMD.deny, fault code 0x70 */
    j     fail

/* Poll the real DMA status register.  x31 is the private link register used
 * by this bare-metal firmware; x1 remains the UART base address.
 */
poll_dma:
    lw    x6, 0x04(x3)
    andi  x7, x6, 4            /* STATUS.fault */
    bne   x7, x0, fail
    andi  x7, x6, 2            /* STATUS.done */
    beq   x7, x0, poll_dma
    jalr  x0, 0(x31)

/* Wait until both the DMA-to-UART word buffer and serial transmitter are
 * empty.  This prevents CPU status markers from interleaving with payload.
 */
wait_uart_drain:
    lw    x6, 0x08(x1)         /* UART STATUS */
    andi  x6, x6, 9            /* bit3=DMA buffered, bit0=TX ready */
    addi  x7, x0, 1
    bne   x6, x7, wait_uart_drain
    jalr  x0, 0(x31)

fail:
    addi  x2, x0, 'F'
    sw    x2, 4(x1)
fail_loop:
    j fail_loop
