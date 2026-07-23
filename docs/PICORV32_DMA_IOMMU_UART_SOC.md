# PicoRV32 + DMA/IOMMU + UART SoC

## Kiến trúc được dùng

```mermaid
flowchart LR
    CPU["PicoRV32 CPU\npicorv32_axi\nAXI4-Lite master"]
    R["AXI4-Lite address router"]
    X["AXI4 system crossbar\n2 masters -> 1 RAM\nread/write arbitration độc lập"]
    RAM["64 KiB AXI RAM\nfirmware + data"]
    REG["DMA/IOMMU AXI4-Lite registers"]
    IOMMU["DMA IOMMU\npage table + 4-entry TLB\npseudo-LRU + R/W permission"]
    DMA["DMA engines\nM2M / S2M / M2S\nBurst / Cycle-stealing / Transparent"]
    UART["UART 8N1\nAXI4-Lite registers\nAXI4-Stream adapter"]
    PINS["External UART\nRX / TX pins"]

    CPU -->|"AXI4-Lite instruction/data"| R
    R -->|"RAM window"| X
    R -->|"control/status"| REG
    R -->|"divider/data/status"| UART
    REG --> IOMMU
    REG --> DMA
    IOMMU -->|"allow + physical address"| DMA
    DMA -->|"AXI4-Full memory master"| X
    X --> RAM
    DMA <-->|"AXI4-Stream words"| UART
    UART <--> PINS
    DMA -.->|"IRQ bit 5"| CPU
    UART -.->|"IRQ bit 4"| CPU
```

IOMMU chỉ bảo vệ các truy cập do DMA phát ra. CPU truy cập RAM và thanh ghi
ngoại vi trực tiếp qua AXI4-Lite. Cách tách này đúng với vai trò của IOMMU:
thiết bị bus-master phải được dịch địa chỉ và kiểm tra quyền trước khi chạm RAM.

## Bản đồ địa chỉ CPU

| Khoảng địa chỉ | Khối | Giao tiếp |
|---|---|---|
| `0x0000_0000-0x0000_FFFF` | RAM 64 KiB | AXI4-Lite vào system crossbar |
| `0x1000_0000-0x1000_00FF` | DMA + IOMMU registers | AXI4-Lite |
| `0x2000_0000-0x2000_00FF` | UART registers | AXI4-Lite |

UART là ngoại vi duy nhất. CPU có thể đọc/ghi byte qua thanh ghi UART; DMA nối
với cùng UART bằng AXI4-Stream để thực hiện memory-to-UART và UART-to-memory.

## Các file chính

| File | Chức năng |
|---|---|
| `src/SoC/dma_mmu_picorv32_soc.sv` | Top tổng thể CPU-DMA-IOMMU-UART-RAM |
| `src/PicoRV32/picorv32_axil_router.sv` | Giải mã ba vùng địa chỉ CPU |
| `src/SoC/dma_mmu_axi_top.sv` | DMA/IOMMU IP đã thiết kế trước đó |
| `src/UART/uart_axil_axis.sv` | UART registers và AXI4-Stream adapter |
| `src/UART/simpleuart_dma.sv` | UART 8N1 byte engine, có RX synchronizer |
| `firmware/build/soc_demo.hex` | Firmware chạy trực tiếp trên PicoRV32 |
| `testbench/tb_dma_mmu_picorv32_soc.sv` | Testbench tự kiểm tra |

## Kết quả self-check

Firmware phát `S`, lập ánh xạ IOMMU, khởi động DMA M2M 16 byte, kiểm tra bốn
word đích và phát `P`. Kết quả ModelSim hiện tại:

```text
[1035000] UART TX byte: 0x53 (S)
[9795000] UART TX byte: 0x50 (P)
[9795000] PASS: PicoRV32 configured IOMMU and DMA; M2M copy verified
SOC TEST PASSED
```

Testbench AXI cấp IP trước đó vẫn dùng để tự kiểm tra đủ M2M, UART-to-memory,
memory-to-UART, ba chế độ truyền và trường hợp IOMMU từ chối quyền.

## Kết quả timing sau tối ưu

| Hạng mục | Kết quả post-route |
|---|---:|
| FPGA | `xc7a35tcpg236-1` |
| Clock đã kiểm chứng | 149.993 MHz (`6.667 ns`) |
| WNS / TNS | `+0.328 ns` / `0 ns` |
| Fmax suy ra từ route | khoảng 157.754 MHz |
| Slice LUT | 4,038 / 20,800 (19.41%) |
| Slice Register | 3,557 / 41,600 (8.55%) |
| BRAM tile | 16 / 50 (32%) |
| DSP | 0 / 90 |

Thiết kế đạt gần 150 MHz nhờ chia pipeline ở đường tra cứu IOMMU, bước chuẩn bị
AXI burst đọc/ghi và đường ALU/compare của PicoRV32. Các thay đổi chỉ tăng độ
trễ khởi động vài chu kỳ; chiều truyền, chế độ DMA, giao thức AXI, quyền IOMMU
và giá trị dữ liệu vẫn giữ nguyên. Post-route đạt WNS `+0.328 ns`; Fmax suy ra
từ critical path hiện tại là khoảng 157.754 MHz.

## Mở bằng Vivado

Trong Vivado Tcl Console chạy:

```tcl
source C:/rtl/rtl/Project_Vivado/scripts/create_unified_project.tcl
```

Sau đó chọn **Run Simulation** để test CPU hoặc **Run Synthesis**. Muốn chạy
cả synthesis và implementation, source
`scripts/run_unified_implementation.tcl`. Chỉ thêm PACKAGE_PIN đúng với
bo mạch khi cần Generate Bitstream; không được đoán chân FPGA.
