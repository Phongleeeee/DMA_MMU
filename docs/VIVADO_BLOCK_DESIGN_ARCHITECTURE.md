# Vivado Block Design architecture view

Run `OPEN_SOC_ARCHITECTURE_DIAGRAM.cmd` from the repository root.  The first
run adds the architecture view to the existing functional project:

`build/vivado/vc707_uart_image_batch_verify/DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch.xpr`

In Vivado, use **IP Integrator -> Open Block Design** and open
`soc_architecture`.

The diagram shows the current SoC at architectural level:

- PicoRV32 CPU and its separate CPU-side MMU.
- AXI4-Lite address router and peripheral configuration paths.
- DMA controller with the DMA-side IOMMU inside the DMA block.
- `System AXI4-Full Interconnect` shared by the CPU and DMA masters.
- `CPU AXI4-Full Master` and `DMA AXI4-Full Master` request/response paths.
- `AXI4-Full Slave` request/response path from the interconnect to AXI BRAM.
- Bidirectional DMA AXI-Stream endpoint mux.
- UART and 4x4 systolic-array endpoints.
- Interrupt, UART, clock, reset, and transparent-mode idle paths.

This `.bd` is a documentation view generated from the current RTL topology.
It is marked `USED_IN_SYNTHESIS=false`, `USED_IN_SIMULATION=false`, and
`USED_IN_IMPLEMENTATION=false` inside the functional project.
The synthesizable and simulated implementation remains
`src/SoC/dma_mmu_picorv32_soc.sv`; therefore opening or regenerating this
diagram does not modify the working implementation project.
