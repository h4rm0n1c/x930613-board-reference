create_clock -name board_clk125 -period 8.000 [get_ports {board_clk125}]
create_clock -name pcie1_refclk -period 10.000 [get_ports {pcie1_refclk}]

# The management lines are asynchronous, passive inputs. Cut only their paths
# into the first synchronizer stage; the meta-to-sync path remains timed.
set_false_path -from [get_ports {i2c_idt_scl i2c_idt_sda i2c_mon_scl i2c_mon_sda}] \
    -to [get_registers {*idt_reader|scl_sync[0]* *idt_reader|sda_sync[0]*}]
