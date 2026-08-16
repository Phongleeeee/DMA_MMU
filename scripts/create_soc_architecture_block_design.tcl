# Vivado IP Integrator architecture view added to the current functional
# VC707 UART image-batch project.
#
# This block design is intentionally a documentation/architecture view.  The
# synthesizable implementation remains src/SoC/dma_mmu_picorv32_soc.sv.  The
# blocks and links below mirror that RTL hierarchy without duplicating its
# large, signal-by-signal AXI wiring.

set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]
set project_xpr [file join $root_dir build vivado \
    vc707_uart_image_batch_verify \
    DMA_IOMMU_PicoRV32_VC707_UART_Image_Batch.xpr]
set bd_name soc_architecture

if {![file exists $project_xpr]} {
    error "Functional project does not exist: $project_xpr"
}

open_project $project_xpr
set original_top [get_property TOP [get_filesets sources_1]]

set existing_bd [get_files -quiet */${bd_name}.bd]
if {[llength $existing_bd] > 0} {
    # Keep an already-created documentation diagram synchronized with the
    # current terminology.  Vivado object names cannot contain spaces, so the
    # GUI shows the requested labels with underscores between words.
    open_bd_design [lindex $existing_bd 0]

    if {[llength [get_bd_cells -quiet System_AXI_Interconnect]] > 0} {
        set_property NAME System_AXI4_Full_Interconnect \
            [get_bd_cells System_AXI_Interconnect]
    }

    foreach rename_pair {
        {CPU_MEMORY_REQUEST CPU_AXI4_FULL_MASTER_REQUEST}
        {CPU_MEMORY_RESPONSE CPU_AXI4_FULL_MASTER_RESPONSE}
        {DMA_AXI4_FULL_REQUEST DMA_AXI4_FULL_MASTER_REQUEST}
        {DMA_AXI4_FULL_RESPONSE DMA_AXI4_FULL_MASTER_RESPONSE}
        {SHARED_RAM_REQUEST AXI4_FULL_SLAVE_REQUEST}
        {SHARED_RAM_RESPONSE AXI4_FULL_SLAVE_RESPONSE}
    } {
        set old_name [lindex $rename_pair 0]
        set new_name [lindex $rename_pair 1]
        if {[llength [get_bd_nets -quiet $old_name]] > 0} {
            set_property NAME $new_name [get_bd_nets $old_name]
        }
    }

    validate_bd_design
    save_bd_design
    puts "Architecture Block Design labels are synchronized."
    puts "Project : $project_xpr"
    puts "Diagram : $existing_bd"
    close_project
    return
}

create_bd_design $bd_name

proc make_block {name pins} {
    set old_instance [current_bd_instance .]
    set cell [create_bd_cell -type hier $name]
    current_bd_instance $cell
    foreach pin $pins {
        set pin_name [lindex $pin 0]
        set pin_dir  [lindex $pin 1]
        set pin_type [lindex $pin 2]
        set pin_width [lindex $pin 3]
        # Empty hierarchy cells are used as labeled architecture blocks.
        # Treat their clock pins as ordinary diagram pins; otherwise Vivado
        # expects a synthesizable clock primitive inside each empty cell.
        if {$pin_type eq "clk"} {
            set pin_type data
        }
        if {$pin_width > 1} {
            create_bd_pin -dir $pin_dir -type $pin_type \
                -from [expr {$pin_width-1}] -to 0 $pin_name
        } else {
            create_bd_pin -dir $pin_dir -type $pin_type $pin_name
        }
    }
    current_bd_instance $old_instance
    return $cell
}

proc connect_named {name objects} {
    create_bd_net $name
    connect_bd_net -net [get_bd_nets $name] {*}$objects
}

# -------------------------------------------------------------------------
# External board-level ports
# -------------------------------------------------------------------------
set clk_port [create_bd_port -dir I -type clk -freq_hz 150000000 sys_clk]
set rst_port [create_bd_port -dir I -type rst sys_resetn]
set_property CONFIG.POLARITY ACTIVE_LOW $rst_port
create_bd_port -dir I uart_rx_i
create_bd_port -dir O uart_tx_o
create_bd_port -dir O cpu_trap_o
create_bd_port -dir O dma_irq_o
create_bd_port -dir O uart_irq_o
create_bd_port -dir O systolic_irq_o

# Request and response are shown separately so the direction of every bus is
# visible.  Each 32-bit line represents the complete named protocol channel,
# not only the payload data bits.
make_block PicoRV32_CPU {
    {clk I clk 1} {resetn I rst 1}
    {M_AXIL_REQ O data 32} {M_AXIL_RSP I data 32}
    {DMA_IRQ I intr 1} {UART_IRQ I intr 1}
    {SYSTOLIC_IRQ I intr 1} {MMU_FAULT_IRQ I intr 1}
    {TRAP O intr 1}
}

make_block CPU_MMU {
    {clk I clk 1} {resetn I rst 1}
    {S_CPU_REQ I data 32} {S_CPU_RSP O data 32}
    {M_BUS_REQ O data 32} {M_BUS_RSP I data 32}
    {FAULT_IRQ O intr 1}
}

make_block AXI_Lite_Address_Router {
    {clk I clk 1} {resetn I rst 1}
    {S_CPU_REQ I data 32} {S_CPU_RSP O data 32}
    {M_RAM_REQ O data 32} {M_RAM_RSP I data 32}
    {M_DMA_CFG_REQ O data 32} {M_DMA_CFG_RSP I data 32}
    {M_UART_CFG_REQ O data 32} {M_UART_CFG_RSP I data 32}
    {M_SYSTOLIC_CFG_REQ O data 32} {M_SYSTOLIC_CFG_RSP I data 32}
    {CPU_BUS_IDLE O data 1}
}

make_block DMA_Controller_with_DMA_side_IOMMU {
    {aclk I clk 1} {aresetn I rst 1}
    {S_AXIL_CFG_REQ I data 32} {S_AXIL_CFG_RSP O data 32}
    {CPU_BUS_IDLE I data 1}
    {M_AXI_MEM_REQ O data 32} {M_AXI_MEM_RSP I data 32}
    {M_AXIS_TX O data 32} {S_AXIS_RX I data 32}
    {ENDPOINT_SELECT I data 1}
    {IRQ O intr 1}
}

make_block AXI_Stream_Endpoint_Mux {
    {clk I clk 1} {resetn I rst 1}
    {S_DMA_TX I data 32} {M_DMA_RX O data 32}
    {M_UART_TX O data 32} {S_UART_RX I data 32}
    {M_SYSTOLIC_TX O data 32} {S_SYSTOLIC_RX I data 32}
    {SELECT_SYSTOLIC I data 1}
}

make_block UART_AXIL_AXIS {
    {clk I clk 1} {resetn I rst 1}
    {S_AXIL_CFG_REQ I data 32} {S_AXIL_CFG_RSP O data 32}
    {S_AXIS_TX I data 32} {M_AXIS_RX O data 32}
    {UART_RX I data 1} {UART_TX O data 1} {IRQ O intr 1}
}

make_block Systolic_Array_4x4 {
    {clk I clk 1} {resetn I rst 1}
    {S_AXIL_CFG_REQ I data 32} {S_AXIL_CFG_RSP O data 32}
    {S_AXIS_INPUT I data 32} {M_AXIS_RESULT O data 32}
    {STREAM_SELECT O data 1} {IRQ O intr 1}
}

make_block System_AXI4_Full_Interconnect {
    {aclk I clk 1} {aresetn I rst 1}
    {S_CPU_REQ I data 32} {S_CPU_RSP O data 32}
    {S_DMA_REQ I data 32} {S_DMA_RSP O data 32}
    {M_RAM_REQ O data 32} {M_RAM_RSP I data 32}
}

make_block AXI_BRAM_System_Memory {
    {aclk I clk 1} {aresetn I rst 1}
    {S_AXI_REQ I data 32} {S_AXI_RSP O data 32}
}

# -------------------------------------------------------------------------
# Clock and reset distribution
# -------------------------------------------------------------------------
set clock_objects [list [get_bd_ports sys_clk]]
foreach pin_path {
    PicoRV32_CPU/clk
    CPU_MMU/clk
    AXI_Lite_Address_Router/clk
    DMA_Controller_with_DMA_side_IOMMU/aclk
    AXI_Stream_Endpoint_Mux/clk
    UART_AXIL_AXIS/clk
    Systolic_Array_4x4/clk
    System_AXI4_Full_Interconnect/aclk
    AXI_BRAM_System_Memory/aclk
} {
    lappend clock_objects [get_bd_pins $pin_path]
}
connect_named SYS_CLK $clock_objects

set reset_objects [list [get_bd_ports sys_resetn]]
foreach pin_path {
    PicoRV32_CPU/resetn
    CPU_MMU/resetn
    AXI_Lite_Address_Router/resetn
    DMA_Controller_with_DMA_side_IOMMU/aresetn
    AXI_Stream_Endpoint_Mux/resetn
    UART_AXIL_AXIS/resetn
    Systolic_Array_4x4/resetn
    System_AXI4_Full_Interconnect/aresetn
    AXI_BRAM_System_Memory/aresetn
} {
    lappend reset_objects [get_bd_pins $pin_path]
}
connect_named SYS_RESETN $reset_objects

# -------------------------------------------------------------------------
# Control plane: CPU -> CPU MMU -> address router -> peripherals
# -------------------------------------------------------------------------
connect_named CPU_AXIL_REQUEST [list \
    [get_bd_pins PicoRV32_CPU/M_AXIL_REQ] \
    [get_bd_pins CPU_MMU/S_CPU_REQ]]
connect_named CPU_AXIL_RESPONSE [list \
    [get_bd_pins CPU_MMU/S_CPU_RSP] \
    [get_bd_pins PicoRV32_CPU/M_AXIL_RSP]]
connect_named MMU_TO_ROUTER_REQUEST [list \
    [get_bd_pins CPU_MMU/M_BUS_REQ] \
    [get_bd_pins AXI_Lite_Address_Router/S_CPU_REQ]]
connect_named ROUTER_TO_MMU_RESPONSE [list \
    [get_bd_pins AXI_Lite_Address_Router/S_CPU_RSP] \
    [get_bd_pins CPU_MMU/M_BUS_RSP]]

connect_named AXIL_DMA_CONFIG_REQUEST [list \
    [get_bd_pins AXI_Lite_Address_Router/M_DMA_CFG_REQ] \
    [get_bd_pins DMA_Controller_with_DMA_side_IOMMU/S_AXIL_CFG_REQ]]
connect_named AXIL_DMA_CONFIG_RESPONSE [list \
    [get_bd_pins DMA_Controller_with_DMA_side_IOMMU/S_AXIL_CFG_RSP] \
    [get_bd_pins AXI_Lite_Address_Router/M_DMA_CFG_RSP]]
connect_named AXIL_UART_CONFIG_REQUEST [list \
    [get_bd_pins AXI_Lite_Address_Router/M_UART_CFG_REQ] \
    [get_bd_pins UART_AXIL_AXIS/S_AXIL_CFG_REQ]]
connect_named AXIL_UART_CONFIG_RESPONSE [list \
    [get_bd_pins UART_AXIL_AXIS/S_AXIL_CFG_RSP] \
    [get_bd_pins AXI_Lite_Address_Router/M_UART_CFG_RSP]]
connect_named AXIL_SYSTOLIC_CONFIG_REQUEST [list \
    [get_bd_pins AXI_Lite_Address_Router/M_SYSTOLIC_CFG_REQ] \
    [get_bd_pins Systolic_Array_4x4/S_AXIL_CFG_REQ]]
connect_named AXIL_SYSTOLIC_CONFIG_RESPONSE [list \
    [get_bd_pins Systolic_Array_4x4/S_AXIL_CFG_RSP] \
    [get_bd_pins AXI_Lite_Address_Router/M_SYSTOLIC_CFG_RSP]]
connect_named CPU_BUS_IDLE_FOR_TRANSPARENT_MODE [list \
    [get_bd_pins AXI_Lite_Address_Router/CPU_BUS_IDLE] \
    [get_bd_pins DMA_Controller_with_DMA_side_IOMMU/CPU_BUS_IDLE]]

# -------------------------------------------------------------------------
# Memory data plane: CPU and DMA arbitrate for the shared AXI BRAM
# -------------------------------------------------------------------------
connect_named CPU_AXI4_FULL_MASTER_REQUEST [list \
    [get_bd_pins AXI_Lite_Address_Router/M_RAM_REQ] \
    [get_bd_pins System_AXI4_Full_Interconnect/S_CPU_REQ]]
connect_named CPU_AXI4_FULL_MASTER_RESPONSE [list \
    [get_bd_pins System_AXI4_Full_Interconnect/S_CPU_RSP] \
    [get_bd_pins AXI_Lite_Address_Router/M_RAM_RSP]]
connect_named DMA_AXI4_FULL_MASTER_REQUEST [list \
    [get_bd_pins DMA_Controller_with_DMA_side_IOMMU/M_AXI_MEM_REQ] \
    [get_bd_pins System_AXI4_Full_Interconnect/S_DMA_REQ]]
connect_named DMA_AXI4_FULL_MASTER_RESPONSE [list \
    [get_bd_pins System_AXI4_Full_Interconnect/S_DMA_RSP] \
    [get_bd_pins DMA_Controller_with_DMA_side_IOMMU/M_AXI_MEM_RSP]]
connect_named AXI4_FULL_SLAVE_REQUEST [list \
    [get_bd_pins System_AXI4_Full_Interconnect/M_RAM_REQ] \
    [get_bd_pins AXI_BRAM_System_Memory/S_AXI_REQ]]
connect_named AXI4_FULL_SLAVE_RESPONSE [list \
    [get_bd_pins AXI_BRAM_System_Memory/S_AXI_RSP] \
    [get_bd_pins System_AXI4_Full_Interconnect/M_RAM_RSP]]

# -------------------------------------------------------------------------
# AXI-Stream data plane: DMA selects UART or the 4x4 systolic accelerator
# -------------------------------------------------------------------------
connect_named DMA_TO_ENDPOINT_AXIS [list \
    [get_bd_pins DMA_Controller_with_DMA_side_IOMMU/M_AXIS_TX] \
    [get_bd_pins AXI_Stream_Endpoint_Mux/S_DMA_TX]]
connect_named ENDPOINT_TO_DMA_AXIS [list \
    [get_bd_pins AXI_Stream_Endpoint_Mux/M_DMA_RX] \
    [get_bd_pins DMA_Controller_with_DMA_side_IOMMU/S_AXIS_RX]]
connect_named DMA_TO_UART_AXIS [list \
    [get_bd_pins AXI_Stream_Endpoint_Mux/M_UART_TX] \
    [get_bd_pins UART_AXIL_AXIS/S_AXIS_TX]]
connect_named UART_TO_DMA_AXIS [list \
    [get_bd_pins UART_AXIL_AXIS/M_AXIS_RX] \
    [get_bd_pins AXI_Stream_Endpoint_Mux/S_UART_RX]]
connect_named DMA_TO_SYSTOLIC_AXIS [list \
    [get_bd_pins AXI_Stream_Endpoint_Mux/M_SYSTOLIC_TX] \
    [get_bd_pins Systolic_Array_4x4/S_AXIS_INPUT]]
connect_named SYSTOLIC_TO_DMA_AXIS [list \
    [get_bd_pins Systolic_Array_4x4/M_AXIS_RESULT] \
    [get_bd_pins AXI_Stream_Endpoint_Mux/S_SYSTOLIC_RX]]
connect_named SYSTOLIC_ENDPOINT_SELECT [list \
    [get_bd_pins Systolic_Array_4x4/STREAM_SELECT] \
    [get_bd_pins AXI_Stream_Endpoint_Mux/SELECT_SYSTOLIC] \
    [get_bd_pins DMA_Controller_with_DMA_side_IOMMU/ENDPOINT_SELECT]]

# UART pins and interrupt/status paths
connect_named UART_RX_SERIAL [list [get_bd_ports uart_rx_i] \
    [get_bd_pins UART_AXIL_AXIS/UART_RX]]
connect_named UART_TX_SERIAL [list [get_bd_pins UART_AXIL_AXIS/UART_TX] \
    [get_bd_ports uart_tx_o]]
connect_named DMA_INTERRUPT [list \
    [get_bd_pins DMA_Controller_with_DMA_side_IOMMU/IRQ] \
    [get_bd_pins PicoRV32_CPU/DMA_IRQ] [get_bd_ports dma_irq_o]]
connect_named UART_INTERRUPT [list \
    [get_bd_pins UART_AXIL_AXIS/IRQ] \
    [get_bd_pins PicoRV32_CPU/UART_IRQ] [get_bd_ports uart_irq_o]]
connect_named SYSTOLIC_INTERRUPT [list \
    [get_bd_pins Systolic_Array_4x4/IRQ] \
    [get_bd_pins PicoRV32_CPU/SYSTOLIC_IRQ] [get_bd_ports systolic_irq_o]]
connect_named CPU_MMU_FAULT_INTERRUPT [list \
    [get_bd_pins CPU_MMU/FAULT_IRQ] \
    [get_bd_pins PicoRV32_CPU/MMU_FAULT_IRQ]]
connect_named CPU_TRAP [list [get_bd_pins PicoRV32_CPU/TRAP] \
    [get_bd_ports cpu_trap_o]]

regenerate_bd_layout -routing
save_bd_design
validate_bd_design -force
save_bd_design

set bd_file [get_files -quiet */${bd_name}.bd]
if {[llength $bd_file] != 1} {
    error "Block design file was not created"
}

# This is a documentation view.  Keep the existing synthesizable RTL top and
# exclude this diagram from all build flows so simulation/implementation and
# the generated bitstream remain unchanged.
set_property USED_IN_SYNTHESIS false $bd_file
set_property USED_IN_SIMULATION false $bd_file
set_property USED_IN_IMPLEMENTATION false $bd_file
set_property TOP $original_top [get_filesets sources_1]
update_compile_order -fileset sources_1

puts ""
puts "SUCCESS: architecture Block Design added to functional project"
puts "Project : $project_xpr"
puts "Diagram : $bd_file"
puts "Open IP Integrator -> Open Block Design -> $bd_name"
close_project
