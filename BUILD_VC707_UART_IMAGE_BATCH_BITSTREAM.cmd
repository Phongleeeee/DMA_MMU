@echo off
setlocal
set "ROOT=%~dp0"
set "VIVADO=D:\2025.1\Vivado\bin\vivado.bat"
set "MAKE=D:\2025.1\Vitis\gnuwin\bin\make.exe"
set "VIVADO_LICENSE=%APPDATA%\XilinxLicense\vivado2018IPs.lic"

if exist "%VIVADO_LICENSE%" set "XILINXD_LICENSE_FILE=%VIVADO_LICENSE%"

pushd "%ROOT%firmware"
"%MAKE%" uart-image-batch
if errorlevel 1 goto :fail_pop
"%MAKE%" vc707-uart-image-batch
if errorlevel 1 goto :fail_pop
popd

call "%VIVADO%" -mode batch -source "%ROOT%scripts\create_vc707_uart_image_batch_project.tcl" -tclargs vc707_uart_image_batch
if errorlevel 1 goto :fail

call "%VIVADO%" -mode batch -source "%ROOT%scripts\run_vc707_uart_image_batch_implementation.tcl" -tclargs vc707_uart_image_batch
if errorlevel 1 (
  echo ERROR: bitstream build failed. Check the Vivado log and VC707 license.
  pause
  exit /b 1
)
echo SUCCESS: bitstream\DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch.bit
pause
endlocal
exit /b 0

:fail_pop
popd
:fail
echo ERROR: firmware or project creation failed.
pause
exit /b 1
