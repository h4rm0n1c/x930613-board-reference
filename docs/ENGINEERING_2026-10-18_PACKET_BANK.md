# Packet admission, eight-lane isolation and health composition

This source-only increment composes the buffered packet lane with lane-local
admission and independent monitor-domain health. It does not change the card's
loaded ABI07 recovery image or establish packet-mode serial-card operation.

## Implementation and evidence boundary

`hardware/ethernet/rtl/ethernet_lane_guard.sv` requires external physical-TX
permission/readiness, a live observed clock, and consecutive PCS block-lock
samples before permitting packets. Async inhibit works with a stopped clock;
release synchronizes and requalifies. Physical TX/PLL/reset policy remains
external: allowing PHY IDLEs cannot depend on receiving valid packets first.

`hardware/ethernet/rtl/ethernet_packet_bank.sv` composes eight independent
packet lanes, clock monitors and coherent 352-bit health captures. A failing
lane flushes uncertain frames and remains independently queryable or timed
out; other lanes do not share its reset or capture request. Stream clocks,
abort/tail fencing and the snapshot word map are specified in
[PACKET_STREAM_INTERFACE](PACKET_STREAM_INTERFACE.md).

The bank's test uses eight unrelated clocks and local XGMII loopback, not
the vendor PCS body, external DAC or a modeled serial channel. No new timing,
power, ALM or physical RAM-block result is implied. The existing one-lane MAP
result does not include the new guards, monitors or snapshot composition.

## Failed first test and diagnostic resolution

The first composed Icarus runs failed exact payload comparison on lane 2,
byte 40. Evidence: `build/ethernet-packet-bank.7klJag/` and
`build/ethernet-packet-bank.sMKeYa/`. A lane-2 stage trace shows the application
driver itself skipped the 40-byte-offset word; the queue/MAC preserved what it
received. The isolated `dynamic-clock-reproducer.sv` and its log in the latter
directory show the automatic task's `@(posedge clk[lane])` waking on times
belonging to another lane. For example, dynamic lane-2 wait at 380.800 ns does
not match static lane-2 edges at 378.000 and 385.200 ns.

The driver now uses constant-select edge controls for each lane. This is a
testbench correction, not a relaxed payload check or an FPGA RTL workaround.
The corrected eight-lane Icarus run passes all packet/fault cases. Paired
Verilator and full-suite completion are recorded below and in the final checkpoint.

Two flat Verilator attempts (`Fj1Q0U`, `ABstLZ` packet-bank directories) were
deliberately terminated after CRC expansion grew to approximately 19 and
21 GiB resident memory respectively. The overlapping builds caused swap
pressure; both were stopped and host memory recovered. They are not test
passes or hardware faults. The final runner uses the installed documented
hierarchical mode with `eth_mac_10g` as one shared compiled model, retaining
eight distinct lane instances and eight build workers. No third-party RTL is
patched and no warning is suppressed by the hierarchy configuration.

The first hierarchical attempt (`K7Kzq2`) then exposed a Verilator 5.032
command-line issue: the `--binary` alias propagated into child library builds,
which reject `--exe` with `--lib-create`. A tiny hierarchical counter probe
passes with explicit `--cc --exe --main --build` flags instead; the bank runner
now uses those explicit flags. Probe source, build and run logs are retained
under `build/ethernet-packet-bank.K7Kzq2/tool-probe/`. The full packet run must
still pass independently; the tool probe does not substitute for it.

## Acceptance and next dependency

Source simulation must demonstrate all eight streams, coherent health word
packing, partial TX tail fencing, partial RX abort independent of ready,
permission/lock/PHY failure, stopped-clock timeout, busy rejection, late-ack
discard and recovery without disrupting a healthy lane. Standalone guard tests
also exercise revoke/restore entirely while its clock is stopped and reset/
event semantics. Both simulators are required; owned warnings fail the bank
runner, while pinned legacy MAC warnings remain visible for production review.

The final optional bank runner freezes and hashes owned RTL, testbench, pinned
external MAC files, its MIT license, manifest and runner before compilation.
Both simulators consume that same input snapshot. Ordinary `make check`
includes the external-dependency-free guard test; the composed MAC test remains
an explicit optional target.

Before a hardware trial, join the generated BASE-R frontend to reviewed board
reset/permission policy, add shared packet capabilities/health CSRs and a bounded
local frame test, then fit and review pin/clock/CDC/coverage results. High-BER
and local/remote fault policy, production session/lease renewal, bonded 40GbE,
and application clock crossings remain open. No GPIO or storage writes are
introduced. Independent whole-card work remains PCIe queued-DMA/interrupt and
recovery semantics, DDR runtime health/ownership, external telemetry routes and
read-only boot/settings ownership evidence; this increment does not close or
replace those rows.

## Final validation

- `make ethernet-lane-guard-sim`: Icarus and Verilator pass at
  `build/ethernet-lane-guard.SqB4Vt/`, zero owned warnings.
- `make ethernet-packet-bank-sim`: all eight lanes pass Icarus and Verilator at
  `build/ethernet-packet-bank.zA5ryO/`. All 15 frozen inputs still hash-match
  maintained sources. The final log retains 160 legacy MAC warning instances
  across hierarchical compiler invocations and zero owned-source warnings.
- Full host-only `make check` through MCP: final job
  `fpga-mcp-job-_0n6bblq`, exit 0 (earlier `glet38cl` also passed before the
  final optional-runner refinement). No new code changes followed final launch.
- Shell syntax and `git diff --check` pass. Graph update is inapplicable:
  `graphify-out/graph.json` does not exist.
- New-bank Quartus synthesis/fitting/timing and all physical programming or
  packet trials were deliberately not run. There is no new bank resource count
  or SOF. Ordinary checks never program hardware.

Exact checkpoint: packet bank (internal record, not published).
Source/log/license/failure evidence is hash-verified outside the build cache at
`<archive>`.
