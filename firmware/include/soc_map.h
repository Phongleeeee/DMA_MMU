#ifndef DMA_MMU_PICORV32_SOC_MAP_H
#define DMA_MMU_PICORV32_SOC_MAP_H

#define SOC_RAM_BASE        0x00000000u
#define SOC_DMA_BASE        0x10000000u
#define SOC_UART_BASE       0x20000000u

#define DMA_CONTROL         (*(volatile unsigned *)(SOC_DMA_BASE + 0x00u))
#define DMA_STATUS          (*(volatile unsigned *)(SOC_DMA_BASE + 0x04u))
#define DMA_SRC_VADDR       (*(volatile unsigned *)(SOC_DMA_BASE + 0x08u))
#define DMA_DST_VADDR       (*(volatile unsigned *)(SOC_DMA_BASE + 0x0cu))
#define DMA_LENGTH_BYTES    (*(volatile unsigned *)(SOC_DMA_BASE + 0x10u))
#define DMA_CONFIG          (*(volatile unsigned *)(SOC_DMA_BASE + 0x14u))
#define DMA_FAULT           (*(volatile unsigned *)(SOC_DMA_BASE + 0x18u))
#define IOMMU_PT_INDEX      (*(volatile unsigned *)(SOC_DMA_BASE + 0x20u))
#define IOMMU_PT_VPN        (*(volatile unsigned *)(SOC_DMA_BASE + 0x24u))
#define IOMMU_PT_PPN        (*(volatile unsigned *)(SOC_DMA_BASE + 0x28u))
#define IOMMU_PT_FLAGS      (*(volatile unsigned *)(SOC_DMA_BASE + 0x2cu))
#define IOMMU_TLB_CTRL      (*(volatile unsigned *)(SOC_DMA_BASE + 0x30u))
#define IOMMU_TLB_HITS      (*(volatile unsigned *)(SOC_DMA_BASE + 0x34u))
#define IOMMU_TLB_MISSES    (*(volatile unsigned *)(SOC_DMA_BASE + 0x38u))

#define UART_DIVIDER        (*(volatile unsigned *)(SOC_UART_BASE + 0x00u))
#define UART_DATA           (*(volatile unsigned *)(SOC_UART_BASE + 0x04u))
#define UART_STATUS         (*(volatile unsigned *)(SOC_UART_BASE + 0x08u))
#define UART_CONTROL        (*(volatile unsigned *)(SOC_UART_BASE + 0x0cu))

#endif

