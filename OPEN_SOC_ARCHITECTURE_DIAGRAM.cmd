@echo off
setlocal
set "ROOT=%~dp0"

call "%ROOT%scripts\select_vivado.cmd"
if errorlevel 1 goto :fail

set "XPR=%ROOT%build\vivado\vc707_uart_image_batch_verify\DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch.xpr"
set "USERPROFILE=%ROOT%.vivado_bd_user"
set "APPDATA=%USERPROFILE%\AppData\Roaming"
set "LOCALAPPDATA=%USERPROFILE%\AppData\Local"
if not exist "%APPDATA%" mkdir "%APPDATA%"
if not exist "%LOCALAPPDATA%" mkdir "%LOCALAPPDATA%"

if not exist "%XPR%" goto :missing_project

echo Adding architecture Block Design to the functional project when needed...
"%VIVADO%" -mode batch -source "%ROOT%scripts\create_soc_architecture_block_design.tcl"
if errorlevel 1 goto :fail

echo Opening the existing functional project with the architecture diagram...
start "" "%VIVADO%" "%XPR%"
exit /b 0

:missing_project
echo ERROR: Functional VC707 project was not found:
echo %XPR%
echo Recreate it with OPEN_VC707_UART_IMAGE_BATCH_PROJECT.cmd first.
pause
exit /b 1

:fail
echo ERROR: Could not create or open the architecture Block Design.
pause
exit /b 1
