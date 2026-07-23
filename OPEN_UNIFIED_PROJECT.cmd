@echo off
set "PROJECT=C:\rtl\rtl\Project_Vivado\build\vivado\unified\DMA_IOMMU_PicoRV32_Unified.xpr"
if not exist "%PROJECT%" (
    echo ERROR: Project not found: %PROJECT%
    pause
    exit /b 1
)
start "" "D:\2025.1\Vivado\bin\vivado.bat" "%PROJECT%"
