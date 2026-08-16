# Program a VC707 bitstream from XSCT.
# Usage: xsct.bat scripts/program_vc707_bitstream.tcl <absolute-bit-file>

if {$argc != 1} {
    puts stderr "Usage: program_vc707_bitstream.tcl <absolute-bit-file>"
    exit 2
}

set bit_file [file normalize [lindex $argv 0]]
if {![file exists $bit_file]} {
    puts stderr "Bitstream not found: $bit_file"
    exit 3
}

connect
targets -set -filter {name =~ "xc7vx485t*"}
puts "Programming VC707 with: $bit_file"
fpga -file $bit_file
puts "PROGRAM_VC707_PASS"
disconnect
exit 0
