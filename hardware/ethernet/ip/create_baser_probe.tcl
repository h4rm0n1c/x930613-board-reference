# Independent 10GBASE-R lanes, generated with installed Quartus 25.1.
# IP component version 19.1 is the version shipped by that installation.
# Generation only: this script neither fits nor programs hardware.
package require -exact qsys 25.1
create_system qsfp_baser_probe
set_project_property DEVICE_FAMILY {Stratix V}
set_project_property DEVICE 5SGSMD5K1F40C1
# XGMII needs 156.25 MHz, not the 257.8125-MHz 40-bit PCS/PMA clock.
# Derive it from the same 644.53125-MHz reference (8/33) for zero ppm
# relative frequency error, as required by UG-01080, Figure 3-10.
add_instance fabric_clock altera_pll 25.1
set_instance_parameter_value fabric_clock device_family {Stratix V}
set_instance_parameter_value fabric_clock gui_pll_mode {Integer-N PLL}
set_instance_parameter_value fabric_clock gui_reference_clock_frequency 644.53125
set_instance_parameter_value fabric_clock gui_number_of_clocks 1
set_instance_parameter_value fabric_clock gui_output_clock_frequency0 156.25
set_instance_parameter_value fabric_clock gui_use_locked true
set_instance_property fabric_clock AUTO_EXPORT true
foreach name {phy0 phy1} {
    add_instance $name altera_xcvr_native_sv 19.1
    set_instance_parameter_value $name device_family {Stratix V}
    set_instance_parameter_value $name channels 4
    set_instance_parameter_value $name enable_std 0
    set_instance_parameter_value $name enable_teng 1
    set_instance_parameter_value $name set_data_rate {10312.5}
    set_instance_parameter_value $name teng_protocol_hint {teng_baser}
    set_instance_parameter_value $name teng_pcs_pma_width 40
    set_instance_parameter_value $name teng_pld_pcs_width 66
    set_instance_parameter_value $name teng_rxfifo_mode {clk_comp}
    set_instance_parameter_value $name teng_rxfifo_pempty 7
    # Expose 64-bit XGMII data and the generated BASE-R control fields.
    set_instance_parameter_value $name enable_simple_interface 0
    set_instance_parameter_value $name bonded_mode {non_bonded}
    # CMU uses a channel PLL that is needed by RX CDR. Dedicated ATX TX PLLs
    # preserve all eight receivers; shared powerdown permits legal PLL merging.
    set_instance_parameter_value $name gui_pll_reconfig_pll0_pll_type {ATX}
    set_instance_parameter_value $name gui_pll_reconfig_pll0_refclk_freq {644.53125 MHz}
    set_instance_parameter_value $name set_cdr_refclk_freq {644.53125 MHz}
    set_instance_parameter_value $name enable_port_rx_is_lockedtodata 1
    set_instance_parameter_value $name enable_port_rx_is_lockedtoref 1
    set_instance_parameter_value $name enable_port_rx_pma_clkout 1
    set_instance_parameter_value $name enable_ports_rx_manual_cdr_mode 1
    set_instance_parameter_value $name enable_port_rx_signaldetect 1
    set_instance_property $name AUTO_EXPORT true
}
add_instance xcvr_reconfig alt_xcvr_reconfig 19.1
set_instance_parameter_value xcvr_reconfig device_family {Stratix V}
set_instance_parameter_value xcvr_reconfig number_of_reconfig_interfaces 16
set_instance_property xcvr_reconfig AUTO_EXPORT true
# Separate PLL, receive, and per-lane transmit controllers permit receive-only
# qualification. TX controller reset inputs stay asserted until deliberately
# armed; PLL/RX startup never implicitly enables a transmitter.
proc reset_controller {name tx rx pll channels plls} {
    add_instance $name altera_xcvr_reset_control 20.1
    set_instance_parameter_value $name device_family {Stratix V}
    set_instance_parameter_value $name SYS_CLK_IN_MHZ 125
    set_instance_parameter_value $name REDUCED_SIM_TIME 0
    set_instance_parameter_value $name CHANNELS $channels
    set_instance_parameter_value $name PLLS $plls
    set_instance_parameter_value $name TX_PLL_ENABLE $pll
    set_instance_parameter_value $name TX_ENABLE $tx
    set_instance_parameter_value $name RX_ENABLE $rx
    set_instance_parameter_value $name TX_PER_CHANNEL 1
    set_instance_parameter_value $name RX_PER_CHANNEL 1
    set_instance_parameter_value $name gui_tx_auto_reset 0
    set_instance_parameter_value $name gui_rx_auto_reset 0
    set_instance_parameter_value $name T_TX_ANALOGRESET 40
    set_instance_parameter_value $name T_TX_DIGITALRESET 20
    set_instance_parameter_value $name T_RX_ANALOGRESET 40
    set_instance_parameter_value $name T_RX_DIGITALRESET 4000
    set_instance_parameter_value $name T_PLL_POWERDOWN 1000
    set_instance_property $name AUTO_EXPORT true
}
reset_controller pll_reset 0 0 1 1 8
reset_controller rx_reset 0 1 0 8 1
for {set lane 0} {$lane < 8} {incr lane} {
    reset_controller tx_reset$lane 1 0 0 1 1
}
save_system qsfp_baser_probe.qsys
