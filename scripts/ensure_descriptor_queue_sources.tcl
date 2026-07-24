# Keep an existing Vivado project compatible with the 8-entry descriptor
# queue upgrade.  New projects already include these files; this helper only
# adds them when an older .xpr is opened after the RTL was upgraded.

proc ensure_descriptor_queue_sources {root_dir} {
    set queue_files [list \
        [file normalize [file join $root_dir "src/DMA/dma_descriptor_fifo.sv"]] \
        [file normalize [file join $root_dir "src/DMA/dma_completion_fifo.sv"]]]

    foreach f $queue_files {
        if {![file exists $f]} {
            error "Missing descriptor queue source: $f"
        }

        # get_files $f can also discover an out-of-project file through the
        # hierarchy parser, so it is not a reliable membership test.  Compare
        # only files that are actually owned by sources_1.
        set present_in_sources 0
        foreach project_file [get_files -quiet -of_objects \
                                  [get_filesets sources_1]] {
            set project_name [file normalize [get_property NAME $project_file]]
            if {$project_name eq $f} {
                set present_in_sources 1
                break
            }
        }
        if {!$present_in_sources} {
            puts "Adding descriptor queue source to existing project: $f"
            add_files -fileset sources_1 -norecurse $f
        }
        set queue_object [get_files -quiet -of_objects [get_filesets sources_1] \
                              [file tail $f]]
        if {[llength $queue_object] == 0} {
            error "Descriptor queue source was not added to sources_1: $f"
        }
        set_property FILE_TYPE SystemVerilog $queue_object
        set_property USED_IN_SYNTHESIS true $queue_object
        set_property USED_IN_IMPLEMENTATION true $queue_object
        set_property USED_IN_SIMULATION true $queue_object
    }
    update_compile_order -fileset sources_1
}
