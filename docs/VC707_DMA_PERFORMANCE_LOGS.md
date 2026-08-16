# VC707 DMA performance logs

## Purpose

One real-board image-batch run creates three independent performance logs for
each DMA mode. All hardware values come from counters in the implemented RTL;
the PC tool does not invent or estimate transfer cycles.

| Log | Measurement boundary |
|---|---|
| `dma_only_<mode>.log` | Source and destination DMA endpoint handshakes |
| `dma_axi_bus_<mode>.log` | Top-level AXI4-Full read/write transactions |
| `system_kit_<mode>.log` | Complete DMA command plus PC-to-VC707 UART time |

Each log contains separate rows for all three transfer directions:

- `M2M`: memory to memory.
- `S2M`: UART/AXI-Stream peripheral to memory.
- `M2S`: memory to UART/AXI-Stream peripheral.

## Measurement formulas

For hardware counters:

```text
speed_MB_s = transferred_bytes * dma_clock_hz / elapsed_cycles / 1,000,000
```

For the complete PC/VC707 UART path:

```text
speed_MB_s = transferred_bytes / elapsed_seconds / 1,000,000
```

`dma_only` counts bytes only when the corresponding source or destination
`valid && ready` handshake occurs. `dma_axi_bus` begins at the AXI address
request and ends at the last read beat or write response. `system_kit` uses
`cfg_start` through `done/fault`, so it also includes scheduling, DMA-side
IOMMU translation and AXI protocol latency.

## Run on VC707

Run commands from `C:\rtl\rtl\Project_Vivado`. Close Vitis Serial Monitor
first because only one program may own COM5.

### Burst

Program `bitstream\DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch.bit`, then run:

```bat
python firmware\tools\uart_multi_image_app.py COM5 --baud 115200 --scenario burst --input-dir firmware\images\uart_batch_128 --output-dir reports\uart_batch_output_burst
```

### Cycle-Stealing

Program
`bitstream\DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch_CycleStealing.bit`, then
run:

```bat
python firmware\tools\uart_multi_image_app.py COM5 --baud 115200 --scenario cycle-stealing --input-dir firmware\images\uart_batch_128 --output-dir reports\uart_batch_output_cycle
```

### Transparent

Program `bitstream\DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch_Transparent.bit`,
then run:

```bat
python firmware\tools\uart_multi_image_app.py COM5 --baud 115200 --scenario transparent --input-dir firmware\images\uart_batch_128 --output-dir reports\uart_batch_output_transparent
```

The tool creates a timestamp subdirectory under the selected output directory.
For example, a Cycle-Stealing run creates:

```text
reports\uart_batch_output_cycle\YYYYMMDD_HHMMSS\dma_only_cycle-stealing.log
reports\uart_batch_output_cycle\YYYYMMDD_HHMMSS\dma_axi_bus_cycle-stealing.log
reports\uart_batch_output_cycle\YYYYMMDD_HHMMSS\system_kit_cycle-stealing.log
```

The three logs are written only after the FPGA returns `PRF1`, all images pass
CRC checking and the batch returns `DONE`. A mismatched bitstream and
`--scenario` value is rejected instead of producing a misleading report.

## Verified real-board results

The verified Burst, Cycle-Stealing and Transparent measurements from the
2026-08-12 VC707 run, including formulas, payload accounting and direct links
to all nine raw logs, are indexed in:

```text
reports/VC707_DMA_PERFORMANCE_REAL_KIT_20260812.md
```

The image+systolic application intentionally creates more S2M/M2S traffic
than the original image payload: every 4x4 tile sends two 16-byte matrix inputs
and receives one 64-byte INT32 result. Therefore the S2M/M2S byte and command
counts must not be interpreted as duplicated host batches.
