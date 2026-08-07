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

set result [file join $root_dir "reports/uart_image_batch_soc_test.log"]
catch {file delete -force $result}
open_project $xpr
set_property top tb_soc_uart_image_batch [get_filesets sim_1]
set_property top_auto_set 0 [get_filesets sim_1]
set_property xsim.simulate.runtime {0 ns} [get_filesets sim_1]
update_compile_order -fileset sim_1
launch_simulation
catch {remove_wave [get_waves *]}
run all
catch {close_sim -force}
close_project

if {![file exists $result]} {
    error "Simulation did not create $result"
}
set fd [open $result r]
set contents [read $fd]
close $fd
if {[string first "MULTI-IMAGE UART/DMA/SYSTOLIC SOC TEST PASSED" $contents] < 0} {
    error "Multi-image regression did not report PASS"
}
puts $contents
