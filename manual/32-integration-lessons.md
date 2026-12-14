# Additional integration lessons and acceptance

These notes close remaining source-review gaps without changing the dated implementation snapshots.
Evidence labels apply to the specified source, simulation or saved card result.
The complete card target still includes memory, PCIe, QSFP, telemetry, clocks, reset, boot, settings and host software.
An application may leave an optional subsystem safely inactive, but that does not complete whole-card acceptance.

## Product control and host software

INFERRED design: one versioned discovery header should describe capability instances and bounded register windows.
Validate magic, major version, lengths, directory counts and every window before using a capability.
Reserved fields read zero; unknown minor capabilities are skipped by length.
Diagnostic ABI 0.7 and the later experimental extensions are not a frozen product ABI.
Do not copy old proposed BAR offsets into a different image without checking its map.
Bulk data uses DMA, with host addresses supplied through a DMA API or IOMMU mapping.

CONFIRMED (saved host result, ABI 0.7): the control driver bound in polling mode and then MSI mode.
One explicit event test delivered an MSI and drained its event record.
Earlier all-ones BAR failures and a completion timeout remain recorded; their exact trigger was unresolved.
After volatile reconfiguration, endpoint BAR registers were zero while Linux retained old assignments.
The guarded reader refused access until targeted removal/rescan reassigned resources.
This demonstrated bounded recovery on that host, not production device-loss handling.
Kernel and userspace source paths both selected UC-minus; a simple cache-mode mismatch was not supported.


Local sources: `docs/CONTROL_ABI.md`, `docs/ENGINEERING_2026-10-23_KERNEL_DRIVER_BIND.md`.

## Memory service and failure recovery

CONFIRMED (RTL simulation): the line fabric keeps aligned 64-byte commands, ordered reads and posted-write completion accounting.
Read credits prevent overflow; rejected reads return zero with an error after older responses.
Posted writes remain busy until completion accounting catches issued writes.
The registered two-entry EMIF command stage breaks combinational waitrequest/control paths while preserving stalled commands.
The operation gate joins data-path drain with HIP completion status; neither alone establishes application completion.
The generated subsystem checks reject unexpected width or burst adapters on the intended point-to-point route.

CONFIRMED (paired simulation): the disposable-data recovery example consumes a fatal read before waiting for retirement.
Waiting for retirement before consuming the failed response would deadlock its drain barrier.
The example waits for both application loss acknowledgement and committed page retirement, in either arrival order.
It then allocates and initializes a new healthy page; another client's allocation remains available.
A fatal zero payload is invalid data, not successful correction.
A timeout retains uncertain ownership; it does not authorize reuse.
Physical runtime DBE retirement, automatic scrub, session free and safe arbitrary mid-operation reset remain open.
The [focused recovery snapshot](../README.md) preserves the reproducible example.

Local sources: `docs/DDR_LINE_FABRIC.md`, `docs/DDR_MEMORY_LIFECYCLE.md`, `docs/DMA_OPERATION_GATE.md`, and `docs/MULTI_PAGE_DMA.md`.

## Board observations and management corrections

CONFIRMED (user visual report): U5 has the T411A marking and R416 is a nominal 1 mΩ shunt feeding U38.
The 400 µV captured shunt drop converts to 0.400 A; the captured 12.196 V gives 4.8784 W.
This is a later conversion of saved readings, not calibrated total-card power.
U65's DG04AP0500 marking still lacks a qualified exact identity.
Related-board MOSFET and PU17 watchdog/LDO leads remain community evidence.
U5/U16 opposite-face placement suggests a bus relationship; it does not prove continuity or U74 ownership.

CONFIRMED (card, TMP411A saved captures): local/remote high limits and THERM setpoints were 85°C; low limits were 0°C.
Hysteresis was 10°C, nominal THERM release 75°C, and conversion rate eight per second.
Local resolution was 0.5°C; remote resolution was 0.0625°C.
The consecutive-alert setting selected one measurement, not two.
N-factor adjustment was zero, with nominal effective factor 1.008.
Offset registers applicable only to the E variant were not treated as valid on the A device.
Configured limits do not establish safe board temperature, alarm routing or shutdown action.

CONFIRMED (earlier observer): the U5 read attempt timed out at preflight with both monitor lines low.
It completed no device read and did not establish a NACK, dead sensor or short.
Later direct-slot host SMBus access superseded that access blocker without proving its physical cause.
The passive image retained 565 input samples and 592 registers, with one known LED output.
Input scan ordering and observed activity did not identify unknown nets or voltages.
A static low is not ground continuity; an unobserved transition is not proof of inactivity.

Local sources: `docs/BOARD_COMPONENT_MARKINGS.md`, `docs/TMP411_LIMITS.md`, `docs/U5_MONITOR_BRINGUP.md`, `docs/PASSIVE_BOARD_OBSERVATION.md`, and `docs/PASSIVE_ACTIVITY_CAPTURE.md`.
The [management](10-management.md), [pins](12-pins-clocks.md) and [telemetry](24-board-telemetry.md) chapters retain the subsystem context.

## Boot interpretation

CONFIRMED (saved captures): saved MSEL samples support Active Serial and fast POR.
They do not establish transition history, watchdog ownership, retry policy or application cold start.
Read the [boot](11-flash.md) and [reset](26-reset-and-power.md) chapters before interpreting older hypotheses.

## Timing, build and evidence discipline

CONFIRMED (design review and build history): combinational IP boundaries repeatedly consumed application timing margin.
Register both directions at HIP, EMIF and reconfiguration interfaces.
Register M20K outputs before logic and wide-register load decisions before the load.
Duplicate and preserve address registers near large distributed tables.
Every CDC needs a named synchronizer, handshake or bounded bundled-data constraint.
Disable debug JTAG masters in product images; exported fabric ECC status avoids their timing burden.

A timing audit must load exactly the same SDC set as the signoff run.
Missing generated IP can silently remove controller constraints and invalidate the analysis.
Positive slack passes its stated timing check; thin margins make later builds less predictable.
Classify failures as local RTL, IP or constraints before changing a design.
Repeated seed and effort sweeps did not solve the Intel AVMM DMA's 250 MHz timing problem.
The project moved to its own Avalon-ST engine.

A saved image's hash identifies bytes; only complete build provenance associates it with source inputs.
A source-as-found checkpoint is not evidence for an older image's source revision.
The source scheduler serializes heavy simulation/build jobs and records process exits, reports and stale-output failures.
Its bounded MCP exposes status, existing reports and host-only checks rather than arbitrary programming access.
Agent routing and machine repair history are operational context, not new card evidence.

Local sources: `docs/DESIGN_RULES.md`, `docs/TIMING_AUDIT.md`, `docs/PCIE_PARTITION_LOCK.md`, `docs/AGENT_TOOLING.md`, and `docs/APPLICATION_READINESS_GATES.md`.
