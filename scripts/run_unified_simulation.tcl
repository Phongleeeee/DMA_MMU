# Run CPU/SoC and full DMA/IOMMU AXI self-checks from one Vivado project.
set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ".."]]
set xpr_file   [file join $root_dir "build/vivado/unified" \
    "DMA_IOMMU_PicoRV32_Unified.xpr"]

if {![file exists $xpr_file]} {
    source [file join $script_dir "create_unified_project.tcl"]
} elseif {[current_project -quiet] eq "" || \
          [file normalize [get_property DIRECTORY [current_project]]] ne \
          [file normalize [file dirname $xpr_file]]} {
    catch {close_sim}
    catch {close_project}
    open_project $xpr_file
}

file mkdir [file join $root_dir "reports"]
set_property top tb_dma_iommu_picorv32_unified [get_filesets sim_1]
set_property top_auto_set 0 [get_filesets sim_1]
set_property xsim.simulate.runtime {20 us} [get_filesets sim_1]
update_compile_order -fileset sim_1

launch_simulation
run all
puts "Unified simulation finished. Check Project_Vivado/reports/unified_verification.log."
