# Fault isolation

| Symptom | First checks | Avoid |
| --- | --- | --- |
| USB cable absent | Power, physical USB cable, USB ID, driver ownership | Changing FPGA user pins |
| JTAG absent | MPSSE plugin, cable enumeration, FTDI ownership | Replacing working drivers without evidence |
| Nios console absent after successful programming | Cable port-name fix in MPSSE version 1.0.2; matching console transport | Tracing physical UART pins for a JTAG UART problem |
| Monitor pads low on an adapter | SMBus contacts, line bias and master ownership | Assuming PCIe lane width proves sideband continuity |
| BARs zero after a volatile reload | Unbound ownership, BME off, Linux resources and scoped recovery | MMIO through stale assignments |
| Power reading seems low | Shunt units, overflow and monitored-rail coverage | Calling one rail total-card input |
| QSFP workbook conflicts with reads | Measured SCL/SDA and printed cage labels | Reversing a working bus to match older labels |
| Endpoint absent | Exact SOF, HIP placement (X0 / AV38 for the full slot), transceiver settings, reset and reference clock | Using the X202 / AV2 group in the full slot |
| Gen3 endpoint stops answering during a BAR read | Read width; Gen3 BAR0 completes only single-dword reads | Slice or `memcpy` copies of the BAR; `lspci -vvv` on the dead endpoint |
| "Command register did not retain value" after a BAR read | Whether the endpoint already answers `ffff`; the failing step in a trace | Treating the restore write as the cause |
| GoblinDMA both directions at once near (card figure omitted) each | DDR stall counters per direction; buffer placement by bank | Expecting the single-direction rates in duplex |
| GoblinDMA channel DDR watchdog fault after a reset under load | Image includes the card-to-host drain fix | Killing the process holding the mappings |
| Gen3 DMA tool refuses; gate status stays active after load | Whether the gate can leave its power-up quarantine on this image | Forcing descriptors past the gate |
| Platform health 0x102 right after a load | Wait for DDR startup qualification to reach 0xf03 | Starting DMA before `ready` |
| BAR read unsafe | Responsive root and endpoint configuration, assigned BARs, ABI | MMIO through an old saved address |
| DMA payload corrupt | Native beat width, chunk limit, address window, ownership, drain | Releasing buffers after uncertain GO |
| Memory excludes pages | Startup map, ECC context, repeated qualification | Copying another card's map |
| Packet batch fails | Retained counters before ARM, new errors, clocks, leases, request admission | Clearing evidence before capture |
| Sensor invalid | Valid flag, sample age, watchdog, clock | Reporting zero as a measured temperature |
| Build exits successfully but fails review | All timing corners, raw bounds, pins, applied options | Loading the SOF anyway |
| Verilator is killed | Kernel OOM evidence, memory use, concurrent large jobs | Starting another large simulation immediately |

Capture state before recovery when the capture is safe.
Keep the image hash, ABI, request identifier, status, counters, host configuration, and time together.
Do not infer a hardware cause from one host freeze.

Evidence: [validation history](../VALIDATION.md).
