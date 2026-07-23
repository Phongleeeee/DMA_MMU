# Open the only project that should be used from now on.
set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ".."]]
set xpr_file   [file join $root_dir "build/vivado/unified" \
    "DMA_IOMMU_PicoRV32_Unified.xpr"]

catch {close_sim}
catch {close_project}
if {![file exists $xpr_file]} {
    source [file join $script_dir "create_unified_project.tcl"]
} else {
    open_project $xpr_file
}
foreach tb_name [list tb_dma_mmu_axi_top.sv tb_dma_mmu_picorv32_soc.sv \
                      tb_dma_iommu_picorv32_unified.sv] {
    set tb_file [get_files -quiet $tb_name]
    if {$tb_file ne ""} {
        set_property used_in_synthesis false $tb_file
        set_property used_in_implementation false $tb_file
        set_property used_in_simulation true $tb_file
    }
}
set_property top dma_mmu_picorv32_soc [get_filesets sources_1]
set_property top tb_dma_iommu_picorv32_unified [get_filesets sim_1]
puts "Opened unified CPU + DMA/IOMMU + AXI project: $xpr_file"
