@echo off
setlocal

rem Build the PicoRV32 demo firmware with the RISC-V tools bundled in Vitis.
set "FW_ROOT=%~dp0"
set "RISCV_BIN=D:\2025.1\Vitis\gnu\riscv\nt\riscv64-unknown-elf\bin"

if not exist "%RISCV_BIN%\riscv64-unknown-elf-gcc.exe" (
    echo ERROR: Vitis RISC-V compiler was not found:
    echo        %RISCV_BIN%
    exit /b 1
)

if not exist "%FW_ROOT%build" mkdir "%FW_ROOT%build"

echo [1/3] Assembly to ELF
"%RISCV_BIN%\riscv64-unknown-elf-gcc.exe" ^
    -march=rv32i -mabi=ilp32 -nostdlib -nostartfiles ^
    -Wl,-Ttext=0 -Wl,-e,_start -Wl,--build-id=none ^
    -o "%FW_ROOT%build\soc_demo.elf" "%FW_ROOT%src\soc_demo.S"
if errorlevel 1 goto :failed

echo [2/3] ELF to raw binary
"%RISCV_BIN%\riscv64-unknown-elf-objcopy.exe" -O binary ^
    "%FW_ROOT%build\soc_demo.elf" "%FW_ROOT%build\soc_demo.bin"
if errorlevel 1 goto :failed

echo [3/3] Binary to 64-KiB AXI-RAM HEX image
python "%FW_ROOT%tools\makehex.py" "%FW_ROOT%build\soc_demo.bin" 16384 ^
    > "%FW_ROOT%build\soc_demo.hex.tmp"
if errorlevel 1 goto :failed
move /y "%FW_ROOT%build\soc_demo.hex.tmp" "%FW_ROOT%build\soc_demo.hex" >nul

echo SUCCESS: %FW_ROOT%build\soc_demo.hex
exit /b 0

:failed
echo ERROR: Firmware build failed. Existing soc_demo.hex was not replaced.
if exist "%FW_ROOT%build\soc_demo.hex.tmp" del "%FW_ROOT%build\soc_demo.hex.tmp"
exit /b 1
