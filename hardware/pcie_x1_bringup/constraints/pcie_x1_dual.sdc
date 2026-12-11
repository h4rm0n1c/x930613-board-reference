create_clock -name board_clk125 -period 8.000 [get_ports {board_clk125}]
create_clock -name pcie1_refclk -period 10.000 [get_ports {pcie1_refclk}]
create_clock -name pcie2_refclk -period 10.000 [get_ports {pcie2_refclk}]
