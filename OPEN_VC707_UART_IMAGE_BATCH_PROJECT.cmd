@echo off
setlocal
set "ROOT=%~dp0"
set "VIVADO=D:\2025.1\Vivado\bin\vivado.bat"
set "MAKE=D:\2025.1\Vitis\gnuwin\bin\make.exe"
set "VIVADO_LICENSE=%APPDATA%\XilinxLicense\vivado2018IPs.lic"

if exist "%VIVADO_LICENSE%" set "XILINXD_LICENSE_FILE=%VIVADO_LICENSE%"

if not exist "%VIVADO%" (
  echo ERROR: Vivado 2025.1 not found at %VIVADO%
  pause
  exit /b 1
)
if not exist "%MAKE%" (
  echo ERROR: Vitis make not found at %MAKE%
  pause
  exit /b 1
)

pushd "%ROOT%firmware"
"%MAKE%" uart-image-batch
if errorlevel 1 goto :fail_pop
"%MAKE%" vc707-uart-image-batch
if errorlevel 1 goto :fail_pop
popd

"%VIVADO%" -mode batch -source "%ROOT%scripts\create_vc707_uart_image_batch_project.tcl" -tclargs vc707_uart_image_batch
if errorlevel 1 goto :fail
start "" "%ROOT%build\vivado\vc707_uart_image_batch\DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch.xpr"
exit /b 0

:fail_pop
popd
:fail
echo ERROR: project creation failed.
pause
exit /b 1
