# PicoRV32 + DMA + IOMMU + AXI SoC

This directory is organized by hardware function.  The canonical Vivado
project is generated from the files below; generated Vivado data is kept under
`build/vivado` and is not mixed with the RTL sources.

## Directory layout

```text
Project_Vivado/
|-- src/
|   |-- DMA/       DMA control, scheduler, and three transfer engines
|   |-- IOMMU/     DMA-side address translation, permissions, TLB, pseudo-LRU
|   |-- PicoRV32/  PicoRV32 CPU core and CPU AXI4-Lite address router
|   |-- AXI/       Shared AXI infrastructure, arbiters, crossbar, and AXI RAM
|   |-- UART/      UART engine and AXI4-Lite/AXI-Stream wrapper
|   `-- SoC/       DMA/IOMMU IP integration and complete SoC top
|-- firmware/
|   |-- src/       RISC-V Assembly source
|   |-- include/   SoC address/register definitions
|   |-- tools/     BIN-to-HEX conversion tool
|   `-- build/     ELF, BIN, and HEX generated firmware files
|-- testbench/     Self-checking DMA/IOMMU, CPU/SoC, and unified tests
|-- constraints/   Active SoC timing constraints
|-- scripts/       Canonical Vivado creation, simulation, and report scripts
|-- reports/       Simulation, throughput, timing, Fmax, and utilization logs
|-- docs/          Architecture documentation and final report
|-- archive/       Legacy RTL/tests/constraints not used by the unified project
`-- build/vivado/  Generated Vivado project and run products
```

## Canonical entry points

- Synthesis top: `dma_mmu_picorv32_soc`
- Simulation top: `tb_dma_iommu_picorv32_unified`
- Vivado project: `build/vivado/unified/DMA_IOMMU_PicoRV32_Unified.xpr`
- Firmware image: `firmware/build/soc_demo.hex`

## Rebuild firmware

Run `firmware/build_firmware.cmd`.  It uses the RISC-V compiler bundled with
Vitis 2025.1 and only replaces the HEX image after every build step succeeds.

## Recreate the Vivado project

From the Vivado Tcl Console:

```tcl
source C:/rtl/rtl/Project_Vivado/scripts/create_unified_project.tcl
```

Use `scripts/run_unified_simulation.tcl` for verification and
`scripts/run_unified_implementation.tcl` for post-route timing/utilization.
