# Dynamic multi-image VC707 targets.  Hardware accepts images at run time over
# UART, so the BRAM initialization file contains firmware only.  Argument 2
# selects the DMA mode while argument 1 keeps each Vivado project independent.
set scenario "burst"
if {$argc > 1} {
    set scenario [string tolower [lindex $argv 1]]
}
switch -- $scenario {
    burst {
        set project_name "DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch"
        set default_output_subdir "vc707_uart_image_batch"
        set firmware_subdir "vc707_uart_image_batch"
        set scenario_label "BURST"
        set sim_firmware_subdir "uart_image_batch"
    }
    cycle {
        set project_name "DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch_CycleStealing"
        set default_output_subdir "vc707_uart_image_batch_cycle"
        set firmware_subdir "vc707_uart_image_batch_cycle"
        set scenario_label "CYCLE-STEALING"
        set sim_firmware_subdir "uart_image_batch_cycle"
    }
    transparent {
        set project_name "DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch_Transparent"
        set default_output_subdir "vc707_uart_image_batch_transparent"
        set firmware_subdir "vc707_uart_image_batch_transparent"
        set scenario_label "TRANSPARENT"
        set sim_firmware_subdir "uart_image_batch_transparent"
    }
    default {
        error "Unknown DMA scenario '$scenario'; use burst, cycle or transparent"
    }
}
if {$argc > 0} {
    set output_subdir [lindex $argv 0]
} else {
    set output_subdir $default_output_subdir
}
set firmware_program "soc_uart_image_batch"
set firmware_hex_name "soc_uart_image_batch.hex"
set soc_axi_addr_width 32
set soc_bram_addr_width 18
set simulation_top "tb_soc_uart_image_batch"

source [file join [file dirname [file normalize [info script]]] \
    "create_vc707_project.tcl"]

# Functional simulation uses divider=4 firmware to keep serial tests fast.
set sim_fw [file normalize [file join $root_dir \
    "firmware/build/$sim_firmware_subdir/soc_uart_image_batch.hex"]]
if {![file exists $sim_fw]} {
    error "Missing simulation firmware for $scenario_label: $sim_fw"
}
set_property generic "MEM_INIT_FILE=$sim_fw" [get_filesets sim_1]
set_property xsim.simulate.runtime {0 ns} [get_filesets sim_1]
update_compile_order -fileset sim_1

puts "Run-time capacity: full-resolution grayscale frames in VC707 DDR3"
puts "Input/output: UART packets; image storage: DDR3; data movement: DMA/IOMMU/AXI4"
puts "Hardware DMA scenario: $scenario_label"
