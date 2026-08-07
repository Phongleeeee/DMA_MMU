# Dynamic multi-image VC707 target.  Hardware accepts images at run time over
# UART, so the BRAM initialization file contains firmware only.
set project_name "DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch"
if {$argc > 0} {
    set output_subdir [lindex $argv 0]
} else {
    set output_subdir "vc707_uart_image_batch"
}
set firmware_subdir "vc707_uart_image_batch"
set firmware_program "soc_uart_image_batch"
set firmware_hex_name "soc_uart_image_batch.hex"
set soc_axi_addr_width 18
set simulation_top "tb_soc_uart_image_batch"

source [file join [file dirname [file normalize [info script]]] \
    "create_vc707_project.tcl"]

# Functional simulation uses divider=4 firmware to keep serial tests fast.
set sim_fw [file normalize [file join $root_dir \
    "firmware/build/uart_image_batch/soc_uart_image_batch.hex"]]
if {![file exists $sim_fw]} {
    error "Missing simulation firmware. Run: make uart-image-batch"
}
set_property generic "MEM_INIT_FILE=$sim_fw" [get_filesets sim_1]
set_property xsim.simulate.runtime {0 ns} [get_filesets sim_1]
update_compile_order -fileset sim_1

puts "Run-time capacity: four grayscale frames, each up to 128x128"
puts "Input/output: UART packets; RAM data movement: DMA/IOMMU/AXI4"
