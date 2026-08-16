# VC707 DMA performance — real-board results

Date: 2026-08-12  
Board: Xilinx VC707 (`xc7vx485tffg1761-2`)  
SoC/DMA clock reported by hardware: 150,000,000 Hz  
UART: COM5, 115,200 baud  
Workload: 10 images, 97,792 payload bytes in total

All values below came from counters in the implemented RTL and from elapsed
time measured by the host program during real VC707 runs. All 10 input/output
images passed the protocol and CRC checks in each DMA mode.

## What the three logs measure

| Log | Real measurement boundary |
|---|---|
| `dma_only_<mode>.log` | DMA source/destination endpoint `valid && ready` activity |
| `dma_axi_bus_<mode>.log` | Top-level AXI4-Full transactions (AR-to-last-R and AW-to-B) |
| `system_kit_<mode>.log` | Complete command from START to DONE plus PC/VC707 UART time |

Hardware throughput is calculated as:

```text
throughput_MB_s = transferred_bytes * 150000000 / elapsed_cycles / 1000000
```

Host UART throughput is calculated as:

```text
throughput_MB_s = transferred_bytes / elapsed_seconds / 1000000
```

## Summary

The values are decimal MB/s. `—` means that the transfer direction does not
use that AXI channel.

| DMA mode | Direction | DMA source | DMA destination | AXI read | AXI write | Complete command |
|---|---:|---:|---:|---:|---:|---:|
| Burst | M2M | 204.683 | 204.683 | 204.512 | 204.227 | 203.547 |
| Burst | S2M | 0.058 | 0.058 | — | 0.058 | 0.058 |
| Burst | M2S | 0.035 | 0.035 | 0.035 | — | 0.035 |
| Cycle-Stealing | M2M | 18.753 | 18.753 | 18.752 | 18.750 | 18.744 |
| Cycle-Stealing | S2M | 0.058 | 0.058 | — | 0.058 | 0.058 |
| Cycle-Stealing | M2S | 0.035 | 0.035 | 0.035 | — | 0.035 |
| Transparent | M2M | 18.105 | 18.105 | 18.104 | 18.102 | 18.096 |
| Transparent | S2M | 0.058 | 0.058 | — | 0.058 | 0.058 |
| Transparent | M2S | 0.035 | 0.035 | 0.035 | — | 0.035 |

The S2M and M2S rows are dominated by the physical 115,200-baud UART and the
per-tile systolic traffic, so their hardware throughput is almost independent
of the selected DMA bus-sharing mode. The M2M row exposes the mode difference
clearly: Burst is fastest; Cycle-Stealing periodically releases the bus;
Transparent waits for `cpu_bus_idle`.

Host end-to-end UART results:

| Mode | Upload S2M | Download M2S | Whole batch |
|---|---:|---:|---:|
| Burst | 0.010465 MB/s | 0.009280 MB/s | 0.009828 MB/s |
| Cycle-Stealing | 0.010466 MB/s | 0.009253 MB/s | 0.009814 MB/s |
| Transparent | 0.010457 MB/s | 0.009256 MB/s | 0.009810 MB/s |

These host rates are expected for a UART configured at 115,200 baud because a
UART byte also carries start/stop framing bits and the application protocol
adds headers, acknowledgements and CRC fields.

## Payload accounting check

The counters do not invent or multiply the image payload. The image workload
contains 97,792 bytes and 6,112 4x4 tiles:

```text
tile_count = 97792 / 16 = 6112 tiles
M2M bytes   = 97792
S2M bytes   = image upload + systolic result tiles
            = 97792 + 6112 * 64 = 488960
M2S bytes   = two 16-byte matrix inputs per tile + final image download
            = 6112 * 32 + 97792 = 293376
```

The command counts follow the same real execution path:

```text
M2M commands = 10 images
S2M commands = 10 uploads + 6112 result-tile writes = 6122
M2S commands = 2 * 6112 tile inputs + 10 downloads = 12234
```

## Raw logs

### Burst

- `kit_perf_burst_20260812/20260812_095149/dma_only_burst.log`
- `kit_perf_burst_20260812/20260812_095149/dma_axi_bus_burst.log`
- `kit_perf_burst_20260812/20260812_095149/system_kit_burst.log`

### Cycle-Stealing

- `kit_perf_cycle_20260812/20260812_095247/dma_only_cycle-stealing.log`
- `kit_perf_cycle_20260812/20260812_095247/dma_axi_bus_cycle-stealing.log`
- `kit_perf_cycle_20260812/20260812_095247/system_kit_cycle-stealing.log`

### Transparent

- `kit_perf_transparent_20260812/20260812_095345/dma_only_transparent.log`
- `kit_perf_transparent_20260812/20260812_095345/dma_axi_bus_transparent.log`
- `kit_perf_transparent_20260812/20260812_095345/system_kit_transparent.log`

