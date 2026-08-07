set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ".."]]
if {$argc > 0} {
    set build_subdir [lindex $argv 0]
} else {
    set build_subdir "vc707_uart_image_batch"
}
set xpr [file join $root_dir "build/vivado/$build_subdir/DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch.xpr"]
if {![file exists $xpr]} {
    error "Project not found: $xpr. Create the UART image-batch project first."
}

open_project $xpr
reset_run synth_1
launch_runs impl_1 -to_step write_bitstream -jobs 6
wait_on_run impl_1
if {[get_property STATUS [get_runs impl_1]] ne "write_bitstream Complete!"} {
    error "Implementation failed: [get_property STATUS [get_runs impl_1]]"
}
open_run impl_1
file mkdir [file join $root_dir reports]
report_timing_summary -file [file join $root_dir reports/uart_image_batch_timing.rpt]
report_utilization -file [file join $root_dir reports/uart_image_batch_utilization.rpt]
set bit_src [get_property PROGRESS [get_runs impl_1]]
set bit_file [file join [get_property DIRECTORY [get_runs impl_1]] \
    "dma_mmu_picorv32_vc707_top.bit"]
file mkdir [file join $root_dir bitstream]
file copy -force $bit_file [file join $root_dir bitstream/DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch.bit]
puts "Implementation complete: $bit_src"
puts "Bitstream: [file join $root_dir bitstream/DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch.bit]"
close_project
