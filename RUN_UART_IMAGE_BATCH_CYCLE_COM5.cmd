@echo off
setlocal
cd /d "%~dp0"
echo Load bitstream: DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch_CycleStealing.bit
python firmware\tools\uart_multi_image_app.py COM5 --baud 921600 --scenario cycle-stealing --input-dir firmware\images\uart_batch_input --output-dir reports\uart_batch_output_cycle
if errorlevel 1 goto :fail
pause
exit /b 0
:fail
echo ERROR: close Vitis Serial Monitor and verify that the Cycle-Stealing bitstream is loaded.
pause
exit /b 1
