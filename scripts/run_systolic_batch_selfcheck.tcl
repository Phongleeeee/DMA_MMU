set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ".."]]
set xpr_file [file join $root_dir \
    "build/vivado/vc707_systolic/DMA_IOMMU_PicoRV32_VC707_Systolic.xpr"]

if {![file exists $xpr_file]} {
    source [file join $script_dir "create_vc707_systolic_project.tcl"]
} elseif {[current_project -quiet] eq ""} {
    open_project $xpr_file
}

set batch_rtl [list \
    [file join $root_dir "src/Systolic/systolic_matmul_4x4.sv"] \
    [file join $root_dir "src/Systolic/systolic_accel_axil_axis.sv"]]
foreach rtl_file $batch_rtl {
    if {[llength [get_files -quiet $rtl_file]] == 0} {
        add_files -fileset sources_1 -norecurse $rtl_file
    }
    set_property file_type SystemVerilog [get_files $rtl_file]
}

set batch_tb [file join $root_dir "testbench/tb_systolic_accel_axil_axis.sv"]
if {[llength [get_files -quiet $batch_tb]] == 0} {
    add_files -fileset sim_1 -norecurse $batch_tb
}
set_property file_type SystemVerilog [get_files $batch_tb]
set_property top tb_systolic_accel_axil_axis [get_filesets sim_1]
set_property top_auto_set 0 [get_filesets sim_1]
set_property xsim.simulate.runtime {1 ms} [get_filesets sim_1]
update_compile_order -fileset sim_1
launch_simulation
close_sim
close_project
exit 0
