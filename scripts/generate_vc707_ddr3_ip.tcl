# Generate the shared VC707 DDR3/MIG and AXI adaptation IPs.
# This script uses an in-memory project, so it does not create a fourth
# user-facing Vivado project.  The generated IP is shared by the Burst,
# Cycle-Stealing and Transparent board projects.

set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ".."]]
set ip_dir     [file normalize [file join $root_dir "ip/vc707_ddr3"]]
set board_mig  "D:/2025.1/data/xhub/boards/XilinxBoardStore/boards/Xilinx/vc707/1.5/mig.prj"
set part_name  "xc7vx485tffg1761-2"
set board_name "xilinx.com:vc707:part0:1.5"

if {![file exists $board_mig]} {
    error "VC707 MIG board configuration not found: $board_mig"
}

file mkdir $ip_dir
create_project -in_memory -part $part_name
if {[llength [get_board_parts -quiet $board_name]] == 0} {
    error "VC707 board definition is not installed: $board_name"
}
set_property board_part $board_name [current_project]
set_property target_language Verilog [current_project]

# Regenerate the three shared IPs from their source configuration.  Removing
# only generated IP directories keeps the script repeatable without creating
# another Vivado project or touching the RTL/firmware tree.
foreach ip_name {vc707_ddr3_mig vc707_axi_clock_converter vc707_axi_dwidth_converter} {
    set old_dir [file join $ip_dir $ip_name]
    if {[file exists $old_dir]} {
        file delete -force $old_dir
    }
}

set mig_xml [file join $ip_dir "vc707_ddr3_1gb_axi.xml"]
set in  [open $board_mig r]
set xml [read $in]
close $in
# The VC707 board wrapper instantiates the DMA engines with three ID bits.
# The two arbitration levels then append two source-routing bits, producing
# the five AXI ID bits supported by MIG and the Xilinx AXI converters.
regsub {<C0_S_AXI_ID_WIDTH>1</C0_S_AXI_ID_WIDTH>} $xml \
       {<C0_S_AXI_ID_WIDTH>5</C0_S_AXI_ID_WIDTH>} xml
set out [open $mig_xml w]
puts -nonewline $out $xml
close $out

create_ip -name mig_7series -vendor xilinx.com -library ip -version 4.2 \
    -module_name vc707_ddr3_mig -dir $ip_dir
set_property -dict [list CONFIG.XML_INPUT_FILE $mig_xml] \
    [get_ips vc707_ddr3_mig]

create_ip -name axi_clock_converter -vendor xilinx.com -library ip \
    -module_name vc707_axi_clock_converter -dir $ip_dir
set_property -dict [list \
    CONFIG.ADDR_WIDTH {32} \
    CONFIG.DATA_WIDTH {32} \
    CONFIG.ID_WIDTH {5} \
    CONFIG.ACLK_ASYNC {1} \
] [get_ips vc707_axi_clock_converter]

create_ip -name axi_dwidth_converter -vendor xilinx.com -library ip \
    -module_name vc707_axi_dwidth_converter -dir $ip_dir
set_property -dict [list \
    CONFIG.ADDR_WIDTH {32} \
    CONFIG.SI_DATA_WIDTH {32} \
    CONFIG.MI_DATA_WIDTH {512} \
    CONFIG.SI_ID_WIDTH {5} \
    CONFIG.SYNCHRONIZATION_STAGES {2} \
] [get_ips vc707_axi_dwidth_converter]

generate_target all [get_ips]
export_ip_user_files -of_objects [get_ips] -no_script -sync -force -quiet

puts "Generated shared VC707 DDR3 IP in: $ip_dir"
puts "MIG: AXI4 512-bit, 32-bit address, 5-bit ID"
puts "Adapter: AXI4 ID5 32-bit/150 MHz -> ID5 32-bit/UI clock -> 512-bit/UI clock"
close_project
