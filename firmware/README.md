# PicoRV32 firmware

`src/soc_demo.S` is the RISC-V RV32I program executed by PicoRV32.  It uses
AXI4-Lite register writes to program the DMA/IOMMU IP and executes the complete
three-directions by three-modes matrix:

| ID | Direction | Mode | Real data used by the regression |
|---|---|---|---|
| D01 | Memory -> Memory | Burst | RAM `0x4000` -> `0x5000` |
| D02 | Memory -> Memory | Cycle-Stealing | RAM `0x4020` -> `0x5020` |
| D03 | Memory -> Memory | Transparent | RAM `0x4040` -> `0x5040` |
| D04 | UART -> Memory | Burst | UART `A0..A7` -> RAM `0x6000` |
| D05 | UART -> Memory | Cycle-Stealing | UART `B0..B7` -> RAM `0x6020` |
| D06 | UART -> Memory | Transparent | UART `C0..C7` -> RAM `0x6040` |
| D07 | Memory -> UART | Burst | RAM bytes `10..17` -> UART |
| D08 | Memory -> UART | Cycle-Stealing | RAM bytes `20..27` -> UART |
| D09 | Memory -> UART | Transparent | RAM bytes `30..37` -> UART |

Before starting the matrix, the firmware programs identity-mapped IOMMU page
table entries for pages `0x4000` to `0x7000`.  It polls the real DMA status,
rejects any IOMMU/DMA fault, compares every memory destination, and emits `P`
only after all nine commands complete successfully.

The firmware then submits Q01: eight independent M2M descriptors (IDs
`0x40..0x47`) to the hardware FIFO before allowing the queue to run.  It waits
for eight real completions, verifies all eight scattered RAM destinations,
checks FIFO completion order/byte counts, and emits UART marker `Q`.  Marker
`P` is emitted only after both D01-D09 and Q01 pass.

UART markers `S`, `1..9`, `A/B/C`, `X/Y/Z`, `Q`, `P`, and `F` coordinate the
firmware with the external self-checker.  They are phase/result handshakes,
not replacement data: `tb_dma_mmu_picorv32_soc.sv` still drives real 8N1 RX
frames and observes the real UART TX byte path.

Run `build_firmware.cmd` to invoke the RISC-V compiler bundled with Vitis 2025.1
and regenerate `build/soc_demo.elf`, `build/soc_demo.bin`, and
`build/soc_demo.hex`.  Vivado loads the HEX file into the AXI RAM model.
