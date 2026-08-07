@echo off
setlocal
cd /d "%~dp0"
python -c "import serial, PIL" >nul 2>nul
if errorlevel 1 (
  echo Installing required Python packages: pyserial and Pillow
  python -m pip install pyserial Pillow
  if errorlevel 1 goto :fail
)
python firmware\tools\uart_multi_image_app.py COM5 --baud 115200 --input-dir firmware\images\uart_batch_input --output-dir reports\uart_batch_output
if errorlevel 1 goto :fail
pause
exit /b 0
:fail
echo ERROR: close Vitis serial terminal and any other app using COM5, then retry.
pause
exit /b 1
