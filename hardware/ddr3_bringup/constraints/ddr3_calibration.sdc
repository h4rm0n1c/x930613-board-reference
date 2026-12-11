# The generated Stratix V UniPHY SDC creates the 125 MHz PLL reference clock
# and derives the memory-interface clocks. Do not add a duplicate clock here.
derive_pll_clocks
derive_clock_uncertainty

set_false_path -to [get_ports {LEDS[*]}]
