# CPU-authorized DMA access controller

## Purpose

`dma_access_controller.sv` is the command-level protection gate between the
DMA command source and the scheduler/IOMMU/data engines.  It implements the
requested protocol:

1. CPU or descriptor FIFO creates a DMA command.
2. The controller captures source, destination, length, direction, mode,
   burst size, queued flag, and descriptor ID.
3. The controller raises `request_pending`; no IOMMU, AXI4, RAM, UART, or
   AXI-Stream request is allowed to start.
4. PicoRV32 reads the captured metadata through AXI4-Lite.
5. PicoRV32 writes GRANT or DENY.
6. GRANT releases exactly one command to the scheduler.  DENY terminates it
   with fault code `0x70` without data-interface activity.

This gate is placed before the scheduler instead of stopping AXI VALID in the
middle of a transfer.  Consequently, authorization cannot leave an AXI read
or write channel half-complete.  RAM and UART do not need to be reconfigured
for every descriptor: they can observe handshakes only after CPU approval.

## AXI4-Lite register map

| Offset | Name | Meaning |
|---:|---|---|
| `0x70` | `ACCESS_CTRL` | bit 0 enables manual CPU authorization |
| `0x74` | `ACCESS_STATUS` | pending, active, denied, queued, type, mode, ID |
| `0x78` | `ACCESS_CMD` | bit 0 GRANT, bit 1 DENY, bit 2 clear denied |
| `0x7c` | `ACCESS_SRC` | captured source IOVA |
| `0x80` | `ACCESS_DST` | captured destination IOVA |
| `0x84` | `ACCESS_LEN` | captured byte count |
| `0x88` | `ACCESS_INFO` | captured burst word count |

`ACCESS_STATUS` fields:

- bit 0: request pending;
- bit 1: a granted command is active;
- bit 2: sticky denied indication;
- bit 3: request came from the descriptor FIFO;
- bits 5:4: transfer type;
- bits 7:6: DMA mode;
- bits 15:8: descriptor ID.

Manual authorization resets disabled to preserve compatibility with older
testbenches.  The unified PicoRV32 firmware explicitly enables it.

## Firmware policy used by the SoC demo

The CPU grants only nonzero-length commands with valid type/mode and these
software-owned IOVA pages:

| Direction | Allowed address policy |
|---|---|
| Memory to memory | source page `0x4`, destination page `0x5` |
| UART to memory | destination page `0x6` |
| Memory to UART | source page `0x7` |

After CPU grant, the IOMMU independently verifies page mapping, page boundary,
and read/write permission.  CPU policy and IOMMU therefore form two separate
protection layers.

## Verification

`tb_dma_mmu_axi_top.sv` directly checks GRANT, DENY, absence of AXI activity
before approval, fault `0x70`, and queued descriptor ID preservation.

`tb_dma_mmu_picorv32_soc.sv` executes the compiled PicoRV32 firmware and logs
all real requests and grants.  The current unified result is:

```text
PASS ACCESS CONTROL: 17 real requests, 17 CPU grants, 0 denies,
0 authorization bypasses
```

The 17 requests consist of nine direction/mode tests and eight queued
scatter-gather descriptors.
