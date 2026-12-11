# Safe operation

Keep forced airflow through the heatsink during operation.
Use a valid temperature sample before a sustained test.
A missing or stale sample must not mean a cool card.

Preserve the FT232H, USB, and JTAG path.
Do not repurpose unknown pins.
A separate UART route to FPGA fabric remains UNKNOWN.

Use these restrictions during exploration:

1. Do not write configuration flash or EEPROM.
2. Do not write an unidentified I2C device.
3. Do not change jumpers or bridge an empty resistor position from inference.
4. Do not load a design with unreviewed package pins.
5. Do not patch an installed Quartus binary.
6. Do not reset a shared host bus to recover one endpoint.
7. Do not release a DMA buffer while the card can still use its address.
8. Do not copy a Gen3 BAR with wide reads; use single 32-bit accesses.
9. Do not poll with a tool that changes card state; poll with a read-only snapshot.

An endpoint that stops answering stalls a host core for each read, up to the completion timeout.
On our host that timeout is up to 50 ms per access.
When an endpoint stops answering, stop all configuration and MMIO access to it.
Set Link Disable on its root port, then remove the endpoint from Linux.
Do not run `lspci -vvv` or other full configuration reads on it first.
Reload the image from that isolated state.

A volatile SOF load changes FPGA SRAM.
It can remove the PCIe endpoint and invalidate all memory allocations.
It can disrupt the host even when configuration flash remains unchanged.
Review the exact image before each hardware load.

Before a load, identify the endpoint, upstream bridge, driver, IOMMU group, DMA state, and recovery image.
Keep unrelated storage and the remote session usable.
Hash the image and preserve its build evidence.
Review package pins, clock constraints, timing corners, and disabled outputs.
Do not use a generic compile-test image on the card.

Keep ordinary checks separate from hardware actions.
The default target, `make check`, and build targets must not program hardware.
A tool named read can still change selectors or acknowledge status.
Inspect its implementation and the matching ABI first.

Evidence: [operating safety](../docs/SAFETY.md) and the [control ABI](../docs/CONTROL_ABI.md).
