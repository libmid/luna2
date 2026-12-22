set CLK_PERIOD 20.0

create_clock -name clk_i -period $CLK_PERIOD [get_ports clk_i]

set IO_DELAY [expr {$CLK_PERIOD * 0.2}]

set_input_delay  $IO_DELAY -clock clk_i [delete_from_list [all_inputs] [get_ports {clk_i rst_ni}]]
set_output_delay $IO_DELAY -clock clk_i [all_outputs]

set_false_path -from [get_ports rst_ni]

set_input_transition 0.1 [all_inputs]
set_load 0.05 [all_outputs]