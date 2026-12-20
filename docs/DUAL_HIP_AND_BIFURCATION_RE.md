# Dual PCIe HIP and bifurcation evidence — 2026-10-18

> **Superseded in part (2026-11-10).** The full-slot link uses Hard IP X0 on the
> AV38 group, not the AV2 group this record calls the selected HIP. See
> [the 2026-11-05 record](ENGINEERING_2026-11-05_PCIE1_MINIMAL.md) and
> [manual chapter 05](../manual/05-pcie.md). The section on Microsoft metadata is not in this release.

Scope: offline extraction from preserved reference constraints/Qsys/RTL/software.
No hardware probing,
Quartus builds, tool overrides or programming occurred. The application target
still uses one endpoint; understanding the unused HIP does not enable it.

## Physical groups, names and evidence

| Physical group | Current reference name | Reference clock +/− | PERST input | Serial channel0 RX +/−; TX +/− | Connector interpretation |
| --- | --- | --- | --- | --- | --- |
| AV2/low-numbered pin group | PCIe1 | AF6/AF5 | AB28 | AV2/AV1; AU4/AU3 | Community lanes0–7; our selected HIP works through user-confirmed connector lane0 |
| AV38/high-numbered pin group | PCIe2 | AF34/AF35 | AC28 | AV38/AV39; AU36/AU37 | Community lanes8–15; full group and lane-index permutation not measured here |

**CONFIRMED on our card:** the AV2-group application HIP negotiates Gen2 x1 on
the lane0-only riser and has passed exact-image control and DDR payload trials.
**COMMUNITY-CONFIRMED/source evidence:** dual-group pin assignments above.
The complete eight-lane order, physical PERST net topology and whether the two
reference clocks share a board-level source remain **UNKNOWN**. Two FPGA input
names do not prove independent motherboard reset signals or oscillators.
Complete per-channel pins remain in [PIN_MAP](PIN_MAP.md).

Reference revision:
`j-marjanovic/pp-sp-reference-design@15e382ec0663fa666e09633eec353ffcc7b49dcf`.
Commit [e29f06a4](https://github.com/j-marjanovic/pp-sp-reference-design/commit/e29f06a453d3b7f9638e1034524396cdbaeda98d)
added the second core and changed the old PCIe1 clock/data names from the
AV38/AF34 group to AV2/AF6. The old PERST assignment must be inspected
separately; this was not a uniform rename of every signal. Do not correlate
old reports with current ports by “PCIe1” alone. LiteX's `pcie_x8`0/1 names,
Microsoft's HIP0/HIP1 names and Quartus's hidden/enabled resource numbering
are also distinct namespaces. Their numeric suffixes do not establish a map.

## What the dual-core reference actually instantiates

Both Qsys modules are `altera_pcie_sv_hip_avmm` v19.1, configured x8,
Gen2/5.0GT/s,100-MHz reference clock. Both advertise **1172:00a7**.
They differ in subsystem device ID1/2 (subsystem vendor01a2), configured port
link number1/2 and BAR-attached System ID values **01a20001/01a20002**.
These are reference-project values, not our current or factory identities.
Configured link number is not a Linux bus/device/function address.

Each BAR0 master reaches its own PIO and System ID block. Each has its own
transceiver reconfiguration instance, `coreclkout` domain, and `nreset_status`
for its local PIO/System ID slaves. Nothing in those connections combines
the HIPs into a single x16 link. See the generated `source-map.json` for exact
Qsys connection records and all70 unique package pins.

The two top-level `npor` inputs **share `pcie_cpu_npor`**, driven by a1-bit
CPU-controlled PIO whose reset value is1 (deasserted). Each `pin_perst` goes
to its corresponding external input. The CLI `pcie reset` writes that common
PIO0, waits100,000us, then writes1: **both HIPs reset together**. It is not a
safe per-link recovery primitive. `pcie status` separately prints speed,
LTSSM state, lane activity and DL-up for both status blocks.

The source therefore does not require a software command to release common
NPOR after the PIO's reset; its reset value already releases it. Complete
power/configuration/PERST timing and early-enumeration readiness are not proved
by source connections. The status sampler uses two sampled stages for a
multibit bundle and timing false paths; that is not coherent-snapshot or CDC
signoff to copy into a production service.

## OCS host-interface distinction — 2026-10-26

The original Microsoft OCS Tray Mezzanine2.0 specification explicitly assigns
CFG_ID00 to1x16,01 to2x8,10 to4x4 and11 to unassigned. This establishes distinct
host modes; the document excludes mezzanine functional requirements. It does
not prove a single Catapult x16 endpoint. Installed Stratix V metadata allows
x1/x2/x4/x8; the acquired racerxdl example is a single Gen1x1 core. No acquired
implementation or own-card capture establishes negotiated x16. Alternative
soft/switch architectures were not found, rather than proved impossible.
See the manufacturer tables and bounded assessment (not published).

## Expected host topology

These are architectural expectations (**INFERRED for untested host modes**),
not new enumeration measurements:

| Host slot wiring/configuration | Expected usable links |
| --- | --- |
| Full x16 wiring, x8/x8 bifurcation, both HIPs active | Two independent root-port links and two endpoints, each at up to x8; same vendor/device IDs are allowed, BDFs differ |
| Full x16 wiring, x8/x8 bifurcation, selected HIP only | One endpoint on its corresponding host link; other link unused |
| Full x16 wiring, ordinary x16 host mode | One host link can train with a suitable HIP at a supported narrower width; two independent endpoints cannot share that one link as though it were two root ports |
| Lane0-only x1 riser | Selected first-lane HIP at x1; second physical group has no data lanes connected; selected path is measured on our card |

The host must actually expose two root ports to enumerate both physical HIPs.
Multiple PCI functions on one endpoint and management/role function identities
in the newer driver are a separate concept from two physical links.
Per-HIP x8 support follows the
[Stratix V device overview](https://www.intel.com/programmable/technical-pdfs/683258.pdf).
No single-x16 aggregation is provided by the recovered dual-core design.

For application logic, missing second-link readiness must not hold the working
primary endpoint or DDR/control platform in reset. If both links later access
shared memory, they need explicit arbitration, DMA ownership and reset/session
boundaries; independently enumerating two BARs does not establish safe sharing.

## Hidden HIP and inactive-controller policy

Preserved `ruurdk/sv_second_pcie_hip` revision
`9a83f54a00059b1b88aa8c6ea08a5bc4bae6d492` interposes the device-database
enabled-resource query for global ID1174964. Its Windows counterpart is
`b11cc4d6a35fd63444f7266d4b493fbdb5e3210e`.
This is tool-availability evidence, not an electrical initialization protocol
or proof of our current Quartus25 behavior. Neither override was used here.
“Hidden second HIP” must not be assumed to mean the connector's upper lanes.

Our reusable application's existing policy remains: omit PCIe2. Do not drive
its transceiver pins as ordinary GPIO or make readiness depend on it. Whether
the compiled image leaves the unused analog resources in the desired inactive
state requires exact-image fitter/generated-source review; omission alone is
not a measured electrical-idle result. No new tie-offs or terminations are
introduced based on this extraction.

## Remaining qualification and reproducibility

Next useful offline work is exact-image review of unused-HIP state and a
dual-endpoint reset/ownership design. Optional live dual-HIP acceptance would
need full slot wiring with x8/x8 enabled; two responsive BDFs; per-link identity,
width/speed and reset/status captures; independent traffic and reset recovery;
and continued Adaptec/host coexistence. The current x1 riser cannot expose the
second physical link. This is a documented dependency, not a request to move
hardware now or a change to the one-endpoint deployment target.

Evidence directory:
`<corpus>/docs/dual-hip-re-20261018/`.
`extract-map.py` verifies reference files byte-for-byte against the pinned Git
revision,70 unique pin assignments,32 serial-port connections, corresponding
clocks/PERST/common NPOR, local endpoint clock/reset wiring, historical naming
change. It uses only saved files
and Git. No source/RTL change or Quartus result is claimed; full RTL/host tests
were unnecessary for this documentation/extraction pass.

Archive:
`<archive>`.
