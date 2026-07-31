# Automated PicoRV32 firmware build.
#
# Default toolchain: Vitis 2025.1 RV32 GNU tools on Windows.
# Override from the command line when necessary, for example:
#   make TOOLCHAIN=D:/another/path/riscv32-xilinx-elf

SHELL := cmd.exe
.SHELLFLAGS := /C

TOOLCHAIN ?= D:/2025.1/Vitis/gnu/riscv/nt/riscv64-unknown-elf/x86_64-w64-mingw32/usr/bin/riscv32-xilinx-elf
PREFIX    ?= riscv32-xilinx-elf
PYTHON    ?= python

CXX      := $(TOOLCHAIN)/$(PREFIX)-g++.exe
OBJCOPY  := $(TOOLCHAIN)/$(PREFIX)-objcopy.exe
READELF  := $(TOOLCHAIN)/$(PREFIX)-readelf.exe

SOURCE      := src/soc_demo.cpp
HEADER      := include/soc_map.h
LINKER      := linker.ld
MAKEHEX     := tools/makehex.py
BUILD_DIR   := build
ELF         := $(BUILD_DIR)/soc_demo.elf
BIN         := $(BUILD_DIR)/soc_demo.bin
HEX         := $(BUILD_DIR)/soc_demo.hex
HEX_TMP     := $(BUILD_DIR)/soc_demo.hex.tmp
RAM_WORDS   := 16384

CXXFLAGS := -std=c++17 -march=rv32i -mabi=ilp32 -Os \
            -ffreestanding -fno-exceptions -fno-rtti \
            -fno-threadsafe-statics -fno-use-cxa-atexit \
            -fno-unwind-tables -fno-asynchronous-unwind-tables \
            -ffunction-sections -fdata-sections -fno-jump-tables \
            -msmall-data-limit=0 -nostdlib -nostartfiles

LDFLAGS := -T "$(LINKER)" -Wl,--gc-sections -Wl,--build-id=none

.PHONY: all verify clean rebuild help check-tools

all: check-tools $(HEX) verify

check-tools:
	@"$(CXX)" --version >nul
	@"$(OBJCOPY)" --version >nul
	@"$(READELF)" --version >nul
	@$(PYTHON) --version >nul

$(BUILD_DIR):
	@$(PYTHON) -c "import os; os.makedirs(r'$(BUILD_DIR)', exist_ok=True)"

$(ELF): $(SOURCE) $(HEADER) $(LINKER) | $(BUILD_DIR)
	@echo [1/4] C++ to ELF32 RV32I
	@"$(CXX)" $(CXXFLAGS) -I"include" $(LDFLAGS) -o "$@" "$(SOURCE)"

$(BIN): $(ELF)
	@echo [2/4] ELF to raw binary
	@"$(OBJCOPY)" -O binary "$<" "$@"

$(HEX): $(BIN) $(MAKEHEX)
	@echo [3/4] Binary to 64-KiB AXI-RAM HEX image
	@$(PYTHON) "$(MAKEHEX)" "$(BIN)" $(RAM_WORDS) > "$(HEX_TMP)"
	@$(PYTHON) -c "import os; os.replace(r'$(HEX_TMP)', r'$(HEX)')"

verify: $(ELF)
	@echo [4/4] Verify ELF class, machine, and ISA
	@"$(READELF)" -h "$(ELF)" | findstr /C:"Class:" /C:"Machine:"
	@"$(READELF)" -A "$(ELF)" | findstr /C:"Tag_RISCV_arch:"
	@echo SUCCESS: $(SOURCE) -^> $(ELF) -^> $(BIN) -^> $(HEX)

clean:
	@echo Cleaning generated firmware files
	@$(PYTHON) -c "import os; [os.remove(p) for p in [r'$(ELF)', r'$(BIN)', r'$(HEX)', r'$(HEX_TMP)'] if os.path.exists(p)]"

rebuild:
	@"$(MAKE)" clean
	@"$(MAKE)" all

help:
	@echo make all       - Build ELF, BIN and HEX, then verify RV32I
	@echo make verify    - Inspect the existing ELF target
	@echo make clean     - Delete generated ELF, BIN and HEX
	@echo make rebuild   - Clean and build everything again
