set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ".."]]
if {$argc > 0} {
    set build_subdir [lindex $argv 0]
} else {
    set build_subdir "vc707_uart_image_batch"
}
set xpr [file join $root_dir "build/vivado/$build_subdir/DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch.xpr"]
if {![file exists $xpr]} {
    error "Project not found: $xpr"
}

open_project $xpr
reset_run synth_1
launch_runs synth_1 -jobs 6
wait_on_run synth_1
set status [get_property STATUS [get_runs synth_1]]
puts "VC707 synthesis status: $status"
if {$status ne "synth_design Complete!"} {
    error "VC707 synthesis failed: $status"
}
open_run synth_1
file mkdir [file join $root_dir reports]
report_utilization -file [file join $root_dir reports/uart_image_batch_post_synth_utilization.rpt]
close_project
