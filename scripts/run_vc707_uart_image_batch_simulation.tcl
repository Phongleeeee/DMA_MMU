set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ".."]]
set scenario "burst"
if {$argc > 1} {
    set scenario [string tolower [lindex $argv 1]]
}
switch -- $scenario {
    burst {
        set default_build_subdir "vc707_uart_image_batch"
        set project_name "DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch"
        set sim_firmware_subdir "uart_image_batch"
        set result_name "uart_image_batch_burst_soc_test.log"
        set expected_dma_mode 0
    }
    cycle {
        set default_build_subdir "vc707_uart_image_batch_cycle"
        set project_name "DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch_CycleStealing"
        set sim_firmware_subdir "uart_image_batch_cycle"
        set result_name "uart_image_batch_cycle_stealing_soc_test.log"
        set expected_dma_mode 1
    }
    transparent {
        set default_build_subdir "vc707_uart_image_batch_transparent"
        set project_name "DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch_Transparent"
        set sim_firmware_subdir "uart_image_batch_transparent"
        set result_name "uart_image_batch_transparent_soc_test.log"
        set expected_dma_mode 2
    }
    default {
        error "Unknown DMA scenario '$scenario'; use burst, cycle or transparent"
    }
}
if {$argc > 0} {
    set build_subdir [lindex $argv 0]
} else {
    set build_subdir $default_build_subdir
}
set xpr [file join $root_dir "build/vivado/$build_subdir/$project_name.xpr"]
if {![file exists $xpr]} {
    # Reuse one of the existing VC707 projects instead of creating another
    # generated project directory.  Older verified builds use a *_verify
    # suffix while Cycle-Stealing and Transparent use their scenario names.
    set candidates [list]
    switch -- $scenario {
        burst {
            lappend candidates \
                [file join $root_dir "build/vivado/vc707_uart_image_batch_verify/$project_name.xpr"] \
                [file join $root_dir "build/vivado/vc707_uart_image_batch_license_verify/$project_name.xpr"]
        }
        cycle {
            lappend candidates \
                [file join $root_dir "build/vivado/vc707_uart_image_batch_cycle/$project_name.xpr"]
        }
        transparent {
            lappend candidates \
                [file join $root_dir "build/vivado/vc707_uart_image_batch_transparent/$project_name.xpr"]
        }
    }
    foreach candidate $candidates {
        if {[file exists $candidate]} {
            set xpr $candidate
            break
        }
    }
}
if {![file exists $xpr]} {
    error "No existing UART image-batch project found for $scenario"
}

set raw_result [file join $root_dir "reports/uart_image_batch_soc_test.log"]
set result [file join $root_dir "reports/$result_name"]
catch {file delete -force $raw_result}
catch {file delete -force $result}
open_project $xpr
set sim_fw [file normalize [file join $root_dir \
    "firmware/build/$sim_firmware_subdir/soc_uart_image_batch.hex"]]
if {![file exists $sim_fw]} {
    error "Missing simulation firmware: $sim_fw"
}
set_property generic "MEM_INIT_FILE=$sim_fw EXPECTED_DMA_MODE=$expected_dma_mode" [get_filesets sim_1]
set_property top tb_soc_uart_image_batch [get_filesets sim_1]
set_property top_auto_set 0 [get_filesets sim_1]
set_property xsim.simulate.runtime {0 ns} [get_filesets sim_1]
update_compile_order -fileset sim_1
launch_simulation
catch {remove_wave [get_waves *]}
run all
catch {close_sim -force}
close_project

if {![file exists $raw_result]} {
    error "Simulation did not create $raw_result"
}
if {$result ne $raw_result} {
    file copy -force $raw_result $result
}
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
