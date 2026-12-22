read_liberty syn/pdk/gf180mcu_fd_sc_mcu7t5v0__tt_025C_5v00.lib
read_verilog build/syn/luna_core_top_netlist.v
link_design luna_core_top
read_sdc syn/luna.sdc

report_checks -path_delay max -format full_clock_expanded \
  -fields {fanout cap slew} -digits 3
report_checks -path_delay max -group_path_count 10 \
  -endpoint_path_count 1 -format end
set path [lindex [find_timing_paths -path_delay max -group_path_count 1] 0]
puts "\n======================"
set prev ""
foreach point [get_property $path points] {
  set pin [get_property $point pin]
  set net [get_nets -of_objects $pin]
  if { $net ne "" } {
    set name [get_full_name $net]
    set base [lindex [split $name /] end]
    if { ![string match "_*_" $base] && $name ne $prev } {
      set arr [format "%.3f" [get_property $point arrival]]
      puts "  ${arr} ns  $name"
      set prev $name
    }
  }
}