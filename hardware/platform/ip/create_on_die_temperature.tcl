# Exact-part sensor-only generation. This does not fit or program a design.
# Integration must supply a constrained 1-MHz clock; no internal divider.
package require -exact qsys 25.1
create_system on_die_temperature
set_project_property DEVICE_FAMILY {Stratix V}
set_project_property DEVICE 5SGSMD5K1F40C1
add_instance sensor altera_temp_sense 25.1
set_instance_parameter_value sensor DEVICE_FAMILY {Stratix V}
set_instance_parameter_value sensor CLK_FREQUENCY 1.0
set_instance_parameter_value sensor CE_CHECK true
set_instance_parameter_value sensor CLR_CHECK true
set_instance_property sensor AUTO_EXPORT true
save_system on_die_temperature.qsys
