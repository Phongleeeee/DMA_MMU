# Self-checking verification

- `tb_dma_mmu_axi_top.sv`: tests all three DMA directions, all three DMA modes,
  IOMMU permission fault behavior, and throughput measurements.
- `tb_dma_mmu_picorv32_soc.sv`: runs the compiled PicoRV32 firmware and checks
  UART plus the firmware-driven memory-to-memory DMA result.
- `tb_dma_iommu_picorv32_unified.sv`: runs both test environments and passes
  only when both component groups pass.

