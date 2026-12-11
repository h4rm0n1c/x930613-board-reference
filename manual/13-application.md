# Application integration

Use board services instead of embedding board assumptions in application logic.
The application interface must state clocks, resets, ownership, backpressure, errors, and recovery.

| Service | Required application contract |
| --- | --- |
| Discovery | Report ABI version, capabilities, valid fields, and unavailable functions. |
| Host interface | Validate native width and request bounds before DMA admission. |
| Memory | Allocate healthy pages; reject stale, unallocated, retired, or foreign ownership. |
| Networking | Report lane state, queue state, lease state, and retained errors. |
| Telemetry | Publish units, validity, age, and source. |
| Events | Retain first failure and identify the affected session or request. |
| Reset | Invalidate old ownership and complete or quarantine outstanding work. |
| Settings | Use only a verified application-owned region with recoverable defaults. |

Keep one common control ABI for the FPGA, Linux driver, and user tools.
The current diagnostic ABI is not a complete production API.
The included October 19 Linux control driver is a dated experimental implementation.
A later driver has measured ABI 0.7 control/event MSI operation.
That later result does not change the preserved source snapshot.
It is not a qualified queued DMA driver.

Do not announce a feature solely because its registers exist.
Capability fields must describe the loaded image and valid operating state.
An inactive subsystem needs an explicit unavailable state.

Use separate clients for separate memory users.
Do not let one client bypass allocation or retirement checks.
A fatal memory event must report affected data loss while preserving unrelated healthy pages.

Production host behavior must include bounded waits, interrupts, close, removal, reset, and power-management handling.
It must preserve unrelated host devices.
PCIe recovery remains a major open requirement.
A previous host freeze has no proved single cause.

Evidence: [whole-card contract](../docs/APPLICATION_PLATFORM.md), [control ABI](../docs/CONTROL_ABI.md), and [Linux control source](../host/linux/catapult-control/Makefile).
