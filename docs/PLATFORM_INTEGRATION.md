# PCIe1 platform-control integration and live validation — 2026-10-14

This record covers the Quartus 25.1 target for the shared control/health
interface, bounded health events, matching host tooling, and the first live
validation on this card. The image was loaded only into FPGA SRAM over JTAG;
configuration flash and EEPROM were not written.

## ABI 0.6 allocation-ack timing fix — SRAM load and live request validation — 2026-10-15

The allocation acknowledgment captures the host ID in the PCIe clock domain
before comparing it with the stable AFI-mailbox result. The rejected-command
counter update is staged, writes are backpressured while the acknowledgment
drains, and reads of that counter wait until both update stages settle. This
preserves the BAR register map while adding one PCIe cycle to result
acknowledgment. Icarus, Verilator and full `make check` passed before the
Quartus build.

**CONFIRMED by Quartus Prime Standard 25.1:** seed 4 completed with zero errors
and 301 warnings. Fitter used 17,521 ALMs, 27,051 registers, 247 M20Ks and
3,524,728 block-memory bits. The SOF is
`build/catapult-diag.B2WaNa/project/catapult_diag.sof`, SHA256
`93ae2b440515e1d23d04b5a6e1794fb7e9904a1331f75d8496dafadc8c7fa3dc`.
Worst setup/hold slack across the four corners is +0.146/+0.030 ns. The top
slow-corner path is PCIe HIP `SYNC_DATA_REG98` to
`platform_control.readdata[2]` through five logic levels; the next path is the
allocation mailbox ID compare at +0.177 ns. TimeQuest still reports incomplete
setup/hold coverage: reserved JTAG TDI/TMS/TDO I/O paths and two illegal
channel-4 PCIe RX PCS clocks. Those findings also appear in the preceding
loaded ABI 0.6 image. These are positive reported-path margins, not timing
signoff.

**CONFIRMED on this card:** after the documented PCIe1-only preflight, the SOF
was loaded with Quartus SRAM operation `P;...catapult_diag.sof@1`. Quartus
reported checksum `0x0548A2D4`, IDCODE `029070DD`, and configuration success
with zero errors/warnings. Load transcript SHA256 is
`29a2e29273f85fb705ddd2f7d2508d1f04e0a1698877de7a101b65c5ef7b46bf`. The
guarded helper removed only `0000:02:00.0` and rescanned only
`0000:00:03.0`; Linux restored BAR0 `0xfa008000` and BAR2 `0xfa000000`, with
PCI command `0x0000`. Two ready BAR0 captures were byte-identical, SHA256
`47529405c13ba1212b6035bfd20d104c0b467cbc56bd6286f436fd9bb6d56e06`. The
card reached ABI 0.6 `READY` with DDR enabled/degraded, 1,048,573 usable pages
and three bad pages. The endpoint remained Gen1 x1, unbound, BME-off, and the
Adaptec mount and SSH route remained intact.

An explicit host allocation returned page 1 with status `GRANTED`. The indexed
bad-page map reported page 1 healthy and the card-wide bad count remained 3.
A same-ID retry using `scripts/test-platform-allocation.c` returned the cached
page and was acknowledged without increasing the rejected-command count. Its
transcript SHA256 is
`7cfb89a167d4a640657862a2c7546b8617cb2be3af518df6d9693bee5762ba8a`. The first
Python `mmap` command probe increased that counter from zero to four even
though the result was granted and drained; the cause is still **UNKNOWN**.
The C probe uses an aligned volatile 32-bit MMIO store. One page is retained in
the allocator until FPGA reset. No page data or DMA transfer was exercised;
the DMA aperture remains invalid and BME remains off.

## PCIe HIP `dlup` wrapper repair and live validation — 2026-10-15

Source tracing found that the Quartus 25.1 generated Stratix V PCIe AVMM
wrapper hard-wired its declared `dlup` output low and left the underlying AST
output unconnected. The build-local source patcher now connects the real AST
signal through the copied wrapper and generated Qsys module. Quartus compile,
fit, assembly and STA all completed with zero errors. The Fitter succeeded
with Auto Fit optimizations skipped; reported analyzed-path slack is positive
(worst setup +0.313 ns and hold +0.029 ns), but timing remains incomplete.
Reserved JTAG/LED ports and vendor-generated channel-4 clocks remain
unconstrained or illegal, so this is not full-chip timing signoff. The SOF is
`build/catapult-diag.EkuWmC/project/catapult_diag.sof`, SHA256
`bbad290cfa2f87cb3953705fb3623f0b19a9ab9a641154fd447630844d8e6134`.

**CONFIRMED on this card:** PCIe1 was unbound with command `0x0000` and BME
off. The image was loaded with Quartus SRAM operation
`P;...catapult_diag.sof@1` only; Quartus reported IDCODE `029070DD` and
configuration success. No flash or EEPROM operation was selected. Following
the load, only stale function `0000:02:00.0` was removed and only upstream
port `0000:00:03.0` rescanned. The endpoint returned as `1172:0001` at Gen1 x1,
with BAR0 `0xfa008000`, BAR2 `0xfa000000`, no driver, and PCI command `0x0000`.
The guarded BAR0 reader kept BME off, temporarily enabled memory decoding, and
restored the original command word.

The first BAR0 read saw `QUALIFY`; a later read reached ABI 0.3 `READY`,
application-ready, with memory enabled/degraded, 1,048,574 usable pages, two
retired pages, and five events with zero drops or rejected acknowledgments.
The PCIe capability was ready and no longer degraded. The raw inventory
`pcie_state` changed from `0x00005ec0` to `0x00005fc0`; bit 8 is the HIP `dlup`
signal, now high and consistent with LTSSM L0 plus one active lane. Linux's
endpoint `DLActive-` remains non-authoritative because the endpoint advertises
`LLActRep-`. The installed Quartus 25.1 Stratix V IP generation source
explicitly errors if DLL-active reporting is enabled for an Endpoint, so this
capability bit is expected to be clear and endpoint `DLActive-` is not a link
health signal. An earlier run reported three retired pages; the current BAR
exposes only the count, so the cause and page-map repeatability across
reconfiguration remain unknown. Final PCI command and BME were off, the
endpoint was unbound, the Adaptec volume stayed mounted, and SSH remained on
`eth0`.

Load transcript:
`build/live-platform/catapult-diag-dlup-fix-volatile-load-20261015.txt`
(SHA256
`13e8b98c2cd75d8fa6fe14d956059497a136aaaa3ccf3e03ec144bd9ec13af28`). The
post-startup BAR0 capture and its immediate repeat are byte-identical, SHA256
`9dd43967d1ed55ea7532d7ee6af7dad5de78d82ed6ab1d49c2ee875c8bd76640`; files
are `build/live-platform/catapult-diag-dlup-fix-bar0-ready-20261015.bin` and
`build/live-platform/catapult-diag-dlup-fix-bar0-repeat-20261015.bin`.

## CDC-hardened mailbox reload and DDR readiness — 2026-10-14

The corrected `make catapult-diag-build` image
`build/catapult-diag.lrDROM/project/catapult_diag.sof` (SHA256
`ebda47b5d722efd97023d1b58df3ecef0d1b2a8e45f4c3ca9bf210a239108d11`)
includes independent asynchronous-assert/synchronous-release reset chains
around the DDR-to-PCIe event mailbox. Its scoped constraints exempt only
asynchronous crossings into first-stage synchronizers and reset recovery from
the external reset sources; all four stage-one-to-stage-two paths remain
timed. The bundled payload is constrained for the mailbox's three destination
edges. `make check` passes, and separate post-fit reports show zero violated
setup, hold, recovery, or removal paths. The worst reported margins are
+0.302, +0.086, +0.694, and +0.159 ns respectively. Full-chip timing remains
incomplete because generated PCIe clocks are ignored and I/O coverage is
limited; 301 Quartus warnings and the MLAB startup caveat remain under review.

**CONFIRMED on this card:** the image was loaded through the FT232H/JTAG chain
using the SRAM `P;...catapult_diag.sof@1` operation only. The transcript is
`build/live-platform/catapult-diag-cdc-reviewed-volatile-load-20261014.txt`
(SHA256 `d33d3b22779cf09bf3ae30d616bad7e850287ef52e91e783d856a1777fb2d5a3`);
Quartus reported IDCODE `0x029070DD` and configuration success. PCI command
remained `0x0000`, but the FPGA BAR registers reset while Linux retained its
resources. The guarded reader refused this mismatch. Removing only
`0000:02:00.0` and rescanning only `0000:00:03.0` restored the endpoint as
`1172:0001`, Gen1 x1, with BAR0 at `0xfa008000` (4 KiB) and BAR2 at
`0xfa000000` (32 KiB). The function remained unbound with bus mastering off.

The guarded BAR0 reader then temporarily enabled memory decoding, kept bus
mastering off, and restored PCI command `0x0000`. Its initial capture observed
ABI 0.3 in `QUALIFY`; the follow-up reached `READY`, application ready, DDR
enabled/degraded, 1,048,574 usable pages, two retired pages, and five events
with no drops or rejected acknowledgments. Capture SHA256 is
`163e1f6216b238508d6bea9266458ede4a4b42f7869ba1a37abac579d27aee53`.
This confirms the existing startup scan, bad-page replay, and allocated-page
smoke path on this boot. No runtime DBE was induced, so runtime retirement
and event delivery remain unverified on hardware; paired Icarus/Verilator
simulation confirms the exact retired page reaches the host event window.
PCIe1 is left unbound with
command `0x0000`; the Adaptec is mounted and SSH remains on `eth0`.

## Reviewed SRAM load and post-load startup recheck — 2026-10-14

**CONFIRMED on this card:** the current reviewed whole-card image
`build/catapult-diag.lrDROM/project/catapult_diag.sof`, SHA256
`ebda47b5d722efd97023d1b58df3ecef0d1b2a8e45f4c3ca9bf210a239108d11`, was
loaded through the FT232H cable using the Quartus SRAM-only operation
`P;...catapult_diag.sof@1`. Programmer log
`build/live-platform/catapult-diag-resume-volatile-load-20261014.txt` has
SHA256 `896243b2091c02a053a3d7e81ac26d9b338a858865b166c3ac417bb6314751b9`.
Quartus reported FPGA IDCODE `029070DD`, configuration checksum `0x0528FD1A`,
and zero errors or warnings. No flash or EEPROM operation was selected.

The function was unbound with PCI command `0x0000`, bus mastering off, and
memory decode off before loading. After configuration, only stale endpoint
`0000:02:00.0` was removed and only upstream port `0000:00:03.0` rescanned.
PCIe1 returned at Gen1 x1 with BAR0 `0xfa008000` (4 KiB) and BAR2
`0xfa000000` (32 KiB); the Adaptec and its mounted filesystem were untouched.

Guarded BAR0 captures temporarily enabled PCI memory decode with bus mastering
off and restored command `0x0000`. Two reads during startup returned ABI 0.3
`QUALIFY`, failure code 0, and zero pages; their identical SHA256 is
`544ce7537555a5c13f94aac00ae53eae7755f3fbff7866a29b7d2c8423a87103`. About
40 seconds later the capture reached `READY`, application and memory enabled
and degraded, with 1,048,573 usable pages and three retired pages. Five events
were present with no drops or rejected acknowledgments. A second ready capture
30 seconds later is byte-identical, SHA256
`ef18905aa51a116a01195fe4dcb1dc31e65c6f92ee34bbf38148d465710738ac`.
The previous snapshot just before reloading this same SOF reported two bad
pages. This confirms a different retired-page count across these two
configuration starts, not a cause or exact page-map difference; the BAR
snapshot exposes the count but not the map. Per-boot/reconfiguration map
repeatability remains **UNKNOWN**.

At final check, PCIe1 remained unbound at Gen1 x1 with bus mastering and memory
decode off, the Adaptec volume remained mounted, and SSH remained on `eth0`.
`make check` passed after this work; it runs host and simulation tests only and
does not program hardware.

## PCIe AER recovery callback implementation — host-only — 2026-10-14

The experimental Linux control driver now quiesces its poll and MSI service on
PCI error notification, rejects further user-triggered BAR access, and asks
the PCI core for a slot reset unless the channel is permanently failed. After
reset it enables memory decoding, clears bus mastering, checks endpoint
identity, BAR type/size and programmed bases against Linux resources, then
reads the ABI header and DMA-idle registers through a recovery-only path. The
event service restarts only after those checks pass;
MSI setup still verifies DMA idle before it enables BME. A failed check leaves
the driver quiesced and reports a disconnect. The recovery sequence follows
the Linux PCI error-recovery callbacks described in the
[kernel PCI recovery guide](https://docs.kernel.org/PCI/pci-error-recovery.html).

**CONFIRMED by host-only checks:** policy tests and the Linux 6.12.90 module
build pass. The module is not loaded, and no AER error, slot reset, or recovery
was induced on the card. Hardware recovery and host stability are **UNVERIFIED**;
this change does not prove that a failed BAR transaction will return rather
than stall the host. The active host/card state remains unbound Gen1 x1 with
PCI command `0x0000`, RAID mounted, and SSH available.

## Latest integrated DDR application-path reload — 2026-10-14

The new whole-card SOF
`build/catapult-diag.ebAQVV/project/catapult_diag.sof` (SHA256
`33b4cb44d9e335fa9aab72be01945cf1fa964224b358550e2db8ec91f62ef9d7`) was
loaded through the FT232H/JTAG chain using only `P;...sof@1`. Quartus reported
IDCODE `0x029070DD` and configuration success. The full log and hash are in
[STATUS](../VALIDATION.md). No flash or EEPROM operation was selected.

After JTAG reconfiguration, Linux still listed `0000:02:00.0` but its BAR
registers read zero, while the PCI command register appeared as `0x0007`
(I/O, memory, and bus-master enables). The function had no driver. The command
word was immediately cleared to `0x0000`; the BAR reader then refused to access
the stale resource record, as designed. With BME off, only that function was
removed and only upstream port `0000:00:03.0` rescanned. Linux re-enumerated
prototype `1172:0001` at Gen1 x1, assigning BAR0 `0xfa008000` (4 KiB) and BAR2
`0xfa000000` (32 KiB). The guarded BAR0 reader temporarily enabled memory
decode only and restored command `0x0000`.

The capture reports ABI 0.3, image `0x02000001`, `READY`, DDR enabled and
degraded, 1,048,573 usable pages, and three retired pages. The composite now
reports memory ready only after a 64-word allocated-page application client
has written and read back through the guarded service and generated EMIF. This
is a bounded first live allocator-to-EMIF proof, not a PCIe DMA or sustained
workload test. The Adaptec remained bound on its separate root port and
`<host-storage>` stayed mounted; SSH remained available on `eth0`. PCIe1 is
left unbound with command `0x0000` and BME off.

The root port currently shows sticky `RxErr`, `FatalErr`, and `SDES` status;
the status was not cleared, so attribution to this JTAG transition is unknown.
The PCIe capability still reports degraded because the HIP `dlup` status does
not agree with root-port L0. The post-JTAG `0x0007` command state is a new
PCIe recovery acceptance issue and needs investigation before relying on
reconfiguration recovery. No host reboot occurred.

## Acceptance audit

| Requirement | Evidence | Result and scope |
| --- | --- | --- |
| Reproducible Quartus target | `make platform-build`; `scripts/build-platform.sh`, platform component Tcl and source QSF/SDC | Fresh generation, synthesis, fit, assembly and four-corner STA completed. Quartus 25.1std.0 build 1129, seed 2, eight processors. No programming operation in this target. |
| Control/health integrated with PCIe1 | Generated `pcie_x1.v`, Qsys map, platform RTL, fit reports and live BAR0 capture | One HIP; BAR0 is 4 KiB with the 32-bit Avalon control component connected at zero. BAR2 retains 32-KiB diagnostics. The live image enumerated as `1172:0001` at `0000:02:00.0`; Linux allocated the intended BAR0 size and ABI 0.3 self-test reads/writes pass on the loaded Gen1 image. |
| Bounded health events | `platform_events.sv`, `platform_control.sv`, Qsys component, both testbenches | Eight records, drop-newest with explicit loss count and sequence gaps, stable head, sequence-checked full-word pop, reset behavior and polling. A level `event_irq` follows queue pending and is routed through Qsys receiver 1 into the PCIe1 HIP beside the DMA interrupt. RTL tests cover pending assertion/clear, ingress/pop, overflow, stale acknowledgments, wrap and reset. The Gen1 route is loaded and BAR0-validated. Generated HIP logic emits MSI message 0; the lab driver enables HIP source bit 1 and BME after verifying DMA idle. Three consecutive post-setup events each delivered one MSI and were drained without new loss. Generic subsystem ingress remains open. |
| Matching host behavior | Capture decoder, `drain_events`, guarded Linux BAR0 reader; host tests and live reads | Both RTL simulations produce identical decoded captures. Bounds, unknown capability types, malformed layouts, bounded polling, torn heads, failed acknowledgments and PCI admission checks pass. Live BAR0 reads and a full-width event acknowledgment were exercised with bus mastering off. |
| Fit, resource and timing review | Gen2 event-route candidate `build/pcie-x1.HY5dEC/`; loaded Gen1 event-route candidate `build/pcie-x1.fG3nS1/` | The Gen1 event-route build completed with zero errors and 229 warnings; 5,575 ALMs, 7,902 registers, 136,832 block-memory bits, 21 RAM blocks, zero DSP blocks. Worst four-corner slack is +0.382 ns setup, +0.035 ns hold, +1.175 ns recovery, +0.081 ns removal, and +0.378 ns minimum pulse width. Timing is not fully constrained. It was loaded and BAR0-validated; the follow-on driver-managed MSI test succeeded. Timing remains not fully constrained. |
| Protected board boundaries | QSF versus final `.pin` comparison and generated Qsys audit | All 41 expected location assignments match. Only user outputs are PCIe1 TX pairs and LED0 at A11. Management pads are inputs, PCIe2 has no endpoint/pins, and USB/UART have no application assignments. Dedicated configuration/JTAG outputs remain tool-managed; no persistent write was performed. |
| Whole-card requirements retained | `APPLICATION_PLATFORM.md`, `CONTROL_ABI.md`, `NEXT_STEPS.md` | Gen2/driver/DMA/recovery, managed DDR/ECC, both QSFP groups, telemetry, cold boot, settings, GPIO and thermal requirements remain on the cumulative register, with unavailable services reported explicitly. |

The latest integrated diagnostic target exposes PCIe1, clocks/reset status,
events, and autonomous full-span DDR qualification with per-page fault
retirement. A live ABI 0.3 read reached `READY` with application memory
enabled, 1,048,574 usable pages and 2 retired pages; the DDR capability is
ready and degraded. The broader supervisor policies are tested in simulation.
Lab Linux driver bind/read/unbind, bounded event acknowledgment, and repeated
MSI delivery are confirmed. Production DMA, runtime DDR health management, and
complete board services are not established; see the latest evidence in
[STATUS](../VALIDATION.md) and [DDR_RELIABILITY](DDR_RELIABILITY.md).

## Full-span qualification live validation — 2026-10-14

The latest whole-card SOF is recorded in [STATUS](../VALIDATION.md), including its
source hash, Quartus reports, volatile JTAG log, and final BAR0 capture. It
completes autonomous startup qualification and reports two retired pages on
this card. Linux needed only PCIe1 removal and upstream-port rescan after the
volatile reload; the guarded BAR0 reader preserved bus mastering off and
restored PCI command `0x0000`. No flash or EEPROM was written.

## Composite startup-health live validation — 2026-10-14

The board's persistent udev rule for FTDI `0403:6014` was checked against the
repository rule and the udev daemon reloaded. The rule releases only the
FT232H interface from `ftdi_sio`; Quartus continued to discover
`JTAG-MPSSE-Blaster [00 Single RS232-HS]` and FPGA IDCODE `029070DD`. No
`/dev/ttyUSB*` device was present. The separate UART route remains **UNKNOWN**
and was not changed.

The composite SOF
`build/catapult-diag.lDAvEm/project/catapult_diag.sof` (SHA256
`be0718245cdb3bb799d6a16a79d79bd40b66adfd2fbaa7abe9914f27bc648c6d`) was
loaded into SRAM only. Its Programmer transcript is
`build/live-platform/catapult-diag-volatile-load-20261014.txt` (SHA256
`b75a42b144e7afeead124326f54a36055c806393b412e3e8808cc8d76d5b297e`). The
initial PCI function kept Linux's cached BARs while the FPGA BAR registers
read zero. With BME and memory decode off, PCIe1 unbound, and the root port at
Gen1 x1, only endpoint `0000:02:00.0` was removed and upstream port
`0000:00:03.0` rescanned. Linux restored BAR0 at `0xfa008000` and BAR2 at
`0xfa000000` for the re-enumerated `1172:0001` endpoint.

The guarded BAR reader enabled memory decode temporarily, kept bus mastering
off, and restored command `0x0000`. Capture
`build/live-platform/catapult-diag-abi03-capture-20261014.bin` (SHA256
`7dd9e75568485efc839b2394fda7173c1831640ce99c129c2e6d171583c9d268`)
reports ABI 0.3, image `0x02000001`, `DEGRADED`, failure 6
(`FAIL_PAGE_MAP`), control ready, application services ready, and memory
disabled. The DDR capability is present/degraded/unready with zero usable and
bad pages. In this design, `application_ready` permits non-memory services;
`memory_enabled` is the independent DDR gate. The result validates status
plumbing and gating, not full-span memory qualification or page retirement.
The live reader did not bind the PCIe driver, enable BME/MSI, or run DMA. The
PuTTY route remained on `eth0`; the Adaptec stayed mounted. No flash/EEPROM
write occurred. The prior host-freeze cause remains **UNKNOWN**.

## Event interrupt route build checkpoint — 2026-10-14

`platform_control.event_irq` mirrors the event queue's `pending` level, while
`event_pending` remains in the health/status conduit for polling and capability
reporting. The custom Qsys component declares the IRQ sender, and
`scripts/generate-platform-qsys.py` connects it as receiver 1 alongside the
existing DMA source. Quartus-generated RTL confirms both sources feed the
HIP's `RxmIrq` input. The HIP metadata still advertises four MSI messages and
disables MSI-X.

`make platform-build` completed using Quartus 25.1 build 1129 with zero errors
and 224 warnings. The SOF SHA256 is
`35272f2e6b4c788a6fe06174bca3c504ab24291613997afc369f4ae9f04337bb`. Fit uses
7,259 ALMs, 10,262 registers, 197,312 block-memory bits, 30 RAM blocks, and no
DSP blocks. Worst multicorner slack is +1.625 ns setup, +0.057 ns hold,
+1.814 ns recovery, +0.092 ns removal, and +0.378 ns minimum pulse width.
Quartus still marks setup and hold as not fully constrained and retains the
generated channel-4 RX clock warnings. The Qsys and Quartus logs are in
`build/pcie-x1.HY5dEC/` and `build/platform.dkVjMw/`.

The first event-route build used the vendor-pattern Gen2 setup and remained
build-only because Gen2 had failed to train on this host. The build script now
accepts `PLATFORM_PCIE_GEN2=0` to build the route in the proven Gen1 link mode;
the default remains `1` for the existing Gen2 investigation target.

## Gen1 event-route volatile load and live BAR0 validation — 2026-10-14

**CONFIRMED on this card:** before loading, JTAG identified the expected
Stratix V `0x029070DD`; PCIe1 was Gen1 x1, the FPGA function was unbound, host
MSI and bus mastering were disabled, and the Adaptec remained bound at x8 with
`<host-storage>` mounted. SSH remained on `eth0` at `<lan-host>`. The
candidate was built with `PLATFORM_PCIE_GEN2=0 make platform-build`, reviewed,
and loaded using only the Quartus Programmer `P;...platform.sof@1` JTAG
operation. The programmer reported checksum `0x033050EB`, IDCODE
`0x029070DD`, and configuration success. No flash or EEPROM operation was
selected. The known Gen1 recovery image remains at
`build/pcie-x1.yZZJJn/quartus/platform.sof` (SHA256
`ff7feeba8fb27746f415aa3816d13be4802ccb391214556ef2e29051ea054ce0`).

The load reset the PCI BAR registers. Removing only stale endpoint
`0000:02:00.0` and rescanning only upstream port `0000:00:03.0` restored the
endpoint at Gen1 x1 with BAR0 at `0xfb708000` (4 KiB) and BAR2 at `0xfb700000`
(32 KiB). The lab driver bound without requesting IRQs or bus mastering and
read ABI `0x00000002`, image `0x02000001`, health `0x00000101` (`WAIT_DDR`,
control ready), zero usable/bad pages, and two events with zero drops or
rejections. The event head was sequence 0, metadata 1, payload `0x100`. The
driver was unbound and unloaded. For the guarded BAR0 capture, PCI memory
decode alone was temporarily enabled while bus mastering stayed off; the exact
original PCI command `0x0000` was restored and verified. The capture decoded
the event capability as present, valid and ready, and its SHA256 was
`ef0227052c9fa53539d5aaaaf66004d86e786a4ace19669954d00e0adafa3461`.

The endpoint still reports `DLActive=0`/`degraded=true` while LTSSM and the
root port report L0/x1 active; this known discrepancy remains unresolved. The
endpoint MSI capability reports `Enable-`, so this load did not test MSI
delivery, driver IRQ handling, event draining, or acknowledgment. The driver
left both records queued. The Adaptec stayed bound at x8 and its mount remained
available. No reboot, flash write, or EEPROM write occurred.

Build evidence is under `build/pcie-x1.fG3nS1/` and
`build/platform.uq3TYb/`; live evidence is under `build/live-platform/`. The
SOF SHA256 is
`fe85cba744b9358f64f10bda3099a8dd9d793577216df36a6e2e3c82534cb6e1`.
Quartus completed with zero errors and 229 warnings; fit uses 5,575 ALMs,
7,902 registers, 136,832 block-memory bits, 21 RAM blocks, and no DSP blocks.
Worst four-corner slack is +0.382 ns setup, +0.035 ns hold, +1.175 ns recovery,
+0.081 ns removal, and +0.378 ns minimum pulse width. Timing remains not fully
constrained, and generated channel-4 RX clock warnings remain. The tested
profile has an x8-capable PCIe1 HIP configured for Gen1 and negotiated at x1
through the lane-0 riser; wider link operation is not established here.

## Gen1 recovery image revalidated — 2026-10-14

After the static Gen2 LTSSM LED probe left PCIe1 at x0, the timing-reviewed
Gen1 platform SOF `build/pcie-x1.yZZJJn/quartus/platform.sof` was reloaded into
FPGA SRAM over the FT232H/JTAG chain. SHA256 remained
`ff7feeba8fb27746f415aa3816d13be4802ccb391214556ef2e29051ea054ce0` and
Quartus Programmer reported `Configuration succeeded`. A rescan of only
`0000:00:03.0` enumerated the endpoint at `0000:02:00.0`, Gen1 x1. The
Adaptec remained at `0000:01:00.0`, bound to `aacraid`, and
`<host-storage>` remained mounted.

The guarded BAR0 reader captured 4 KiB and decoded ABI 0.2, image
`0x02000001`, `WAIT_DDR`, `control_ready=true`, and
`application_ready=false`. Capture SHA256
`ef0227052c9fa53539d5aaaaf66004d86e786a4ace19669954d00e0adafa3461` matches
the earlier successful capture. Linux had bus mastering disabled; only the
PCI memory-decode bit was enabled temporarily for the read, then the exact
original PCI command word `0x0000` was restored and verified. The card is now
back on the Gen1 platform image; the Gen2 LED probe is no longer loaded. No
flash/EEPROM write or reboot occurred. This revalidates basic Gen1 enumeration
and BAR0 access, not sustained stability, interrupt delivery, driver behavior,
or consumer-grade reset/recovery.

### Reviewed Gen1 reload and BAR0 recapture — 2026-10-14

The known timing-reviewed platform SOF was reloaded to SRAM from
`build/pcie-x1.yZZJJn/quartus/platform.sof` (SHA256
`ff7feeba8fb27746f415aa3816d13be4802ccb391214556ef2e29051ea054ce0`).
Quartus Programmer checksum was `0x032E9316`; the Stratix V IDCODE was
`0x029070DD`; configuration succeeded. Linux retained its old endpoint entry,
so only `0000:02:00.0` was removed and only upstream port `0000:00:03.0` was
rescanned. The endpoint returned at Gen1 x1 with a 4-KiB non-prefetchable
BAR0; no driver was bound.

The guarded BAR0 capture decoded ABI 0.2, image `0x02000001`, `WAIT_DDR`,
`control_ready=true`, and `application_ready=false`. Capture SHA256
`ef0227052c9fa53539d5aaaaf66004d86e786a4ace19669954d00e0adafa3461` matches
the earlier card capture. Bus mastering stayed disabled. Only PCI memory decode
was temporarily enabled; the exact original PCI command word `0x0000` was
restored and verified. The root port reports 2.5 GT/s x1 with Data Link Active,
while the BAR0 PCIe1 capability reports `degraded=true`; this status mismatch
remains open. Root-port AER `RxErr`/`SDES` bits are sticky from earlier link
trials, so they are not evidence of a new error during this reload. The
Adaptec remained bound and `<host-storage>` stayed mounted. No reboot,
configuration-flash write, or EEPROM write occurred. Programmer log and
capture are in `build/live-platform/`.

## Build and evidence

- Project: `build/pcie-x1.zkU9XE/quartus/platform.qpf`.
- Reports and image: `build/pcie-x1.zkU9XE/quartus/platform.{map,fit,sta}.rpt`
  and `platform.sof`.
- Generation/compile logs: `build/platform.BiCO05/`.
- Input hashes and generated-source comparison: `input-audit.json` in that
  log directory (captured post-synthesis; not a pre-build manifest).
- Pin, endpoint, BAR and artifact audit: `integration-audit.json` there.
- SOF SHA256: `9b6b2786e99744f3a9fc479056cfe4a0597470ff5650a52218a3cf084996c07f`.
- Final MCP `make check`: exit 0. Control captures:
  `build/platform-control.F0Qjnm/`; event tests:
  `build/platform-events.UScV75/`. Reader admission/capture tests use fake sysfs.

The restored live image includes the PCIe readiness correction described below. Its
project and reports are in `build/pcie-x1.yZZJJn/quartus/`; the full compile
log is `build/platform.KG666i/compile.log`. SOF SHA256:
`ff7feeba8fb27746f415aa3816d13be4802ccb391214556ef2e29051ea054ce0`.
After the event-drain check, the BAR0 capture is
`build/live-platform/platform-bar0-final.capture.bin`, SHA256
`587abdd3f8971fa5d29a61c5e75da5682be59ae47882c6338c45283267309c65`.
After link recovery, the capture is
`build/live-platform/platform-bar0-recovered.capture.bin`, SHA256
`ef0227052c9fa53539d5aaaaf66004d86e786a4ace19669954d00e0adafa3461`.
JTAG load logs are in `build/live-platform/`.

The latest **vendor-pattern Gen2 x1 candidate** is
`build/pcie-x1.8DBXGe/quartus/platform`; its compilation log is
`build/platform.0Colrh/compile.log`, and its SOF SHA256 is
`752f95f0e76b6e228a3e87be05130aa0b38c3a5a9041d88dfca5ee4616004a55`. Its
generated Qsys matches the installed `ep_g2x1.qsys` pattern: HIP at Gen1
baseline, PCIe reconfiguration driver set to Gen2, x1 lane mask, and 64-bit
Avalon interface. All 13 expected lane-0/top-level pin assignments match. It
was loaded to volatile SRAM and did not train a link; the active image was
restored to the Gen1 image above.

The earlier **direct-HIP Gen2 x1 candidate** is
`build/pcie-x1.bI8UAM/quartus/platform`, SOF SHA256
`72311ea105b7db18931b7c44bbcd1bff46ae8d123626cc2bdde6e2f87fb08552`. It set
the HIP itself to Gen2, unlike the installed reference project. It also failed
to link and is not a conclusive test of the vendor-supported startup pattern.
An intermediate vendor-pattern build at `build/pcie-x1.ILfj9o/quartus/` was
not loaded because its reset recovery timing was negative; that revealed and
led to correction of the missing Gen1 `npor` reset-chain constraints.

A timing-corrected **Gen2 x8 build candidate** is under
`build/pcie-x1.5ybWXf/quartus/`, SOF SHA256
`f4b3967a18290910699f0b63d1115b332523597b9d427b2e21b72057fe0d4ea5`.
Its Qsys HIP uses the 128-bit Avalon width required by the Gen2 x8 mode and
reported positive four-corner timing. It also failed to link when loaded.
Neither failed candidate is a claim that the Stratix V HIP or this card can
never operate at Gen2; root cause remains unknown.

The **static LED link probe** is built at
`build/pcie-x1.1esKCl/quartus/platform`, SOF SHA256
`80ee87ad0e7d5ebb0472f8436f9a7f95359a77345e46ac5f5efce2b003d02c64`.
It uses the same vendor-pattern Gen2 x1 PCIe configuration and maps the
readout onto the documented eight board LEDs. The compile completed with zero
Quartus errors and 166 warnings; worst four-corner slacks are setup +2.333 ns,
hold +0.056 ns, recovery +4.110 ns, removal +0.080 ns and minimum pulse width
+0.400 ns. This candidate was loaded into volatile SRAM. PCIe1 stayed at x0
after a root-port-only rescan; the Adaptec stayed bound and its RAID filesystem
remained mounted.

The readout is deliberately static: LED[4:0] holds the HIP LTSSM state sampled
after 25 million PCIe core-clock cycles (about 200 ms at 125 MHz); LED5 is
PERST#, LED6 is local HIP reset released, and LED7 is the sample-captured flag.
LED index order and pad mapping are in [PIN_MAP](PIN_MAP.md). Physical LED
polarity and the captured state have not yet been confirmed by visual report.
The known Gen1 recovery SOF remains
`build/pcie-x1.yZZJJn/quartus/platform.sof`.

The image identifier `0x02000001` is an experimental design revision marker,
not a cryptographic build identity; use the artifact/input hashes for exact
support and reproduction records. No license has been selected for this repo.

## Timing review and limitations

Four corners were analyzed: slow/fast 900 mV at 0°C and 85°C. The latest
vendor-pattern Gen2 x1 build's worst reported slacks across them are setup
**+2.402 ns**, hold **+0.056 ns**, recovery **+4.830 ns**, removal **+0.090 ns**,
minimum pulse width **+0.400 ns**. The earlier direct-HIP Gen2 x1 build
reported setup +2.163 ns, hold +0.012 ns, recovery +3.992 ns, removal +0.086
ns and minimum pulse width +0.200 ns. The timing-corrected Gen2 x8 candidate
also reported positive worst slack: setup +0.344 ns, hold +0.055 ns, recovery
+0.685 ns, removal +0.084 ns, minimum pulse width +0.178 ns.
There are no negative timing-requirement critical warnings in the final build.
The new constraints apply the installed vendor PMA test-bus treatment after
HIP clock creation and isolate the boot-reset source only at the verified HIP
synchronization chains; ordinary downstream logic remains timed.

Quartus still says setup/hold are not fully constrained. The unconstrained
ports listed are reserved JTAG TDI/TMS inputs and TDO output, not application
I/O. Two generated RX PCS clock definitions for channel 4 are marked illegal;
these vendor-definition warnings remain for clocking review before broader
board/application signoff. No fabricated JTAG delays or blanket false paths
were added to hide them. Vendor unused-port and ignored-filter warnings also
remain. Positive reported slack is therefore build evidence, not full-chip
signoff.

The earlier image `build/pcie-x1.XhcpAQ/quartus/platform.sof` is superseded and
must not be loaded: it had an automatically assigned LED0 pad and failing
timing. Its launcher also failed after Quartus finished because the script was
edited while running. The corrected fresh target above completed its launcher
normally and uses the reviewed LED0 assignment.

## Live hardware validation — 2026-10-14

**CONFIRMED on this card:** after each volatile load, PCIe1 root port
`0000:00:03.0` trained to Gen1 x1 with Data Link Active. The Adaptec remained
at `0000:01:00.0` on the separate root port, its `aacraid` driver stayed bound,
and `<host-storage>` remained mounted. The FPGA function was unbound and
bus-mastering disabled. FPGA reconfiguration reset its PCI BAR registers while
Linux retained its previous assignment, so the stale `0000:02:00.0` entry was
removed and only root port `0000:00:03.0` was rescanned. Linux then assigned
BAR0 `0xfb708000–0xfb708fff` (4 KiB) and BAR2 `0xfb700000–0xfb707fff` (32 KiB)
inside the root port's existing 1-MiB memory window. No machine-wide PCI rescan
or reboot was needed.

The guarded `scripts/read-platform-pcie.py` captured all 4 KiB of BAR0 using a
read-only mapping. With no driver bound, the PCI command register started at
`0x0000`; a temporary write enabled only memory decoding (`MEM=1`,
`BUSMASTER=0`) and the original command word was restored to `0x0000` after
each capture. The reader made no PCI BAR assignment, DMA, or BAR MMIO write.
The final capture decodes ABI 0.2, image `0x02000001`, `WAIT_DDR`,
`control_ready=true`, `application_ready=false`, `memory_enabled=false`, and
two health events before draining. DDR, QSFP0/1, telemetry and settings are
absent/unqualified, not fabricated as ready.

The link later dropped with the image still loaded. At 09:13 the root port
reported width x0, `Surprise Down`, and `RxErr`; endpoint config reads returned
all ones. Removing the stale Linux endpoint and rescanning only the root port,
then invoking its supported PM reset, did not restore the link. Reloading the
same volatile SOF over JTAG and rescanning PCIe1 restored Gen1 x1 and the BAR.
The recovery capture is `build/live-platform/platform-bar0-recovered.capture.bin`,
SHA256 `ef0227052c9fa53539d5aaaaf66004d86e786a4ace19669954d00e0adafa3461`.
The restored link remained at x1 for 50 seconds of read-only observation
(`build/live-platform/link-stability.log`). The AER bits are sticky status and
do not identify the underlying cause; sustained stability and recovery without
JTAG reload remain unverified.

The first capture showed the PCIe1 capability not ready even though Linux had
an active link and the BAR answered reads. BAR2's independent inventory word
was `0x00005ec0`: reset delay done, PERST# high, LTSSM `01111`, and lane-active
mask `0001`, but the raw `dlup` bit was zero. The
[Stratix V PCIe guide](https://www.intel.com/programmable/technical-pdfs/683411.pdf)
defines LTSSM `01111` as L0; the [Hard IP guide](https://cdrdv2-public.intel.com/655062/ug-01097-1_5.pdf)
defines `dlup` as the Data Link Control and Management State Machine's DL_Up
state. The wrapper now marks PCIe1 ready from L0 plus a nonzero lane mask and
marks the capability degraded when that disagrees with `dlup`. The live
directory reports `ready=true, degraded=true`. The mismatch needs follow-up;
the host link and control transactions themselves work.

The live event queue initially contained sequences 0 and 1. A one-off
user-space Python `mmap` assignment acknowledged sequence 0 and advanced the
rejected counter by two, so it did not meet the full-dword command contract.
A native aligned 32-bit MMIO store acknowledged sequence 1; queue count changed
from 1 to 0 and the rejected counter stayed at 2. This supports using ordered
driver MMIO access (`writel` semantics); Python buffer assignment is not a safe
transport for the command register. No bulk-memory path was exercised.

The first live `read-board-inventory.py` attempt uncovered a host-reader bounds
bug: it mapped one 4-KiB page but added the BAR2 `0x6000` offset again when
indexing the mapping. The tool now maps the page containing the snapshot and
reads the eight words there. Its corrected live read returned the expected
`CAPI` signature and ABI `0x00010008`; PCI command and BAR2 values were
restored, with bus mastering off. `make check` passed after this fix and the
PCIe-ready RTL change. The platform image remains volatile and will be lost on
a card or host power cycle.

### Fresh raw PCIe status repeat — 2026-10-14

After the reviewed Gen1 SOF reload and fresh BAR0 capture, the guarded
`scripts/read-board-inventory.py 0000:02:00.0` probe again returned
`pcie_state=0x00005ec0` and validity bitmap `0x0000001f`. Decoding the
hand-authored snapshot layout gives reset-delay-done=1, PERST#=1, raw
`dlup`=0, LTSSM=`01111` (L0), and active-lane mask=`0001`. This repeats the
earlier on-card observation. The `CAPI` signature and ABI also confirm that the
expected inventory image answered the BAR2 read. The host tool temporarily
enabled memory decoding only, kept bus mastering off, and restored command
`0x0000` and BAR2 `0xfb700000`; no BAR MMIO write was issued. The Adaptec
remained bound to `aacraid`, and `<host-storage>` remained mounted.

Immediately afterward, read-only PCI configuration reads reported root-port
Link Status `0x7011` (`DLActive=1`, Gen1 x1) and endpoint Link Status `0x1011`
(`DLActive=0`, Gen1 x1). Thus the endpoint's standard PCIe status bit agrees
with the HIP's raw `dlup=0`, while the root port reports its own link active;
the BAR2 inventory transaction still completed. This narrows the mismatch to
the endpoint/HIP-side link-active indication rather than an incorrectly
decoded root-port bit. It does not establish why PCIe transactions complete
with that endpoint indication low.

Intel's [Stratix V test-signal reference](https://docs.altera.com/r/docs/683411/current/test-signals)
defines `test_in[7]` as disabling low-power negotiation, requires
`test_in[4:3]=2'b01`, and requires `test_in[31:8]=0`; the current PCIe wrapper
constant `32'h00000088` conforms to those documented settings. The same
vendor guide defines `dlup` as the Data Link Control and Management State
Machine's DL_Up state, while LTSSM `01111` is L0. This makes the status
disagreement repeatable and leaves its cause unresolved; do not infer healthy
consumer-grade recovery from L0 alone. No constant or RTL behavior was changed
from this probe.

### Reviewed volatile reload and BAR0 recapture — 2026-10-14

The timing-reviewed Gen1 platform SOF was reloaded to FPGA SRAM over the
FT232H/JTAG chain. `quartus_pgm` reported device ID `0x029070DD`, checksum
`0x032E9316`, and `Configuration succeeded` with zero errors or warnings; the
complete log is `build/live-platform/gen1-platform-jtag-load.log`. No flash or
EEPROM operation was selected. The Linux endpoint's BAR registers reset during
configuration, so the stale `0000:02:00.0` record was removed and only its
upstream port `0000:00:03.0` was rescanned. The endpoint returned at Gen1 x1
with the 4-KiB BAR0 and 32-KiB BAR2 assigned. The Adaptec on `0000:01:00.0`
remained bound and `<host-storage>` stayed mounted.

The guarded BAR0 reader captured ABI 0.2, image `0x02000001`, control ready,
`WAIT_DDR`, and application/memory not ready. Its SHA256
`ef0227052c9fa53539d5aaaaf66004d86e786a4ace19669954d00e0adafa3461` matches
the earlier reviewed-image capture. To satisfy the reader's admission check,
PCI memory decoding was enabled temporarily with bus mastering off; the exact
original endpoint command word `0x0000` was restored and verified afterward.
The root reports Link Status `0x7011` (Gen1 x1, Data Link Active); the endpoint
reports `0x1011` (Gen1 x1, Data Link Active clear). The BAR read completed
despite that endpoint/HIP status mismatch. Root-port AER `RxErr`/`SDES` and
device-status error bits are sticky from earlier trials and were not cleared;
this reload is not evidence of a new error or a sustained-stability test.

### PCIe reset/reconfiguration source comparison — 2026-10-14

Source review found no obvious missing transceiver-reconfiguration reset in
the current integration. The generated Gen1 system's reconfiguration driver
uses `board_clk125`; its reset input is inactive because the wrapper ties
`reconfig_xcvr_reset_reset_n` high. The recovered Storey Peak [reference
project](https://github.com/j-marjanovic/pp-sp-reference-design/tree/15e382ec0663fa666e09633eec353ffcc7b49dcf)
at HEAD `15e382ec0663fa666e09633eec353ffcc7b49dcf` uses the board's 125-MHz
system clock, ties the Qsys system reset inactive,
and routes `PERST#` plus a reset-value-high Nios PIO into the PCIe HIP's
`npor` input. Our integration instead holds HIP `npor` low for 100 ms from the
PCIe reference clock, then gates it with `PERST#`. This is a source comparison
against recovered community code, not a measurement of that original design's
behavior on this card. It confirms distinct reset implementations but does
not identify one as the cause of the Gen2 failure or the current `dlup` state.
Leave both configurations unchanged until a bounded trace captures reset,
reconfiguration-driver activity, and LTSSM together during startup.

### Gen2 link trial and Gen1 recovery — 2026-10-14

**CONFIRMED on this host/card/riser:** an initial Gen2 x8 candidate and two
Gen2 x1 candidates were loaded through volatile JTAG. The first x1 candidate
set the HIP itself to Gen2, which differs from the installed vendor Gen2 x1
reference; it is not a conclusive test of that configuration. An intermediate
candidate used the reference pattern but had negative reset recovery timing
and was not loaded. The latest x1 candidate uses the vendor pattern (HIP Gen1
baseline, reconfiguration driver Gen2), x1 lane mask, 64-bit Avalon interface,
and positive timing in all four corners. It was loaded but still did not
establish a link: PCIe1 remained width x0, endpoint configuration reads were
absent, and the root port recorded sticky Surprise Down and Receiver Error
status. Removing the stale endpoint and rescanning only the root port did not
recover it. The x8 candidate also used the direct-HIP Gen2 setup, so its failed
link is not conclusive for the vendor Gen2 x8 startup pattern.

The host root port advertises a 5-GT/s maximum, while the normal target is
2.5 GT/s. Temporarily changing only that root-port target to 5 GT/s and
requesting retraining with the direct-HIP Gen2 x1 image also did not produce a
link. The target speed was restored to Gen1. The latest vendor-pattern image
also failed while the target was at Gen1. This narrows the issue beyond the
earlier HIP parameter mismatch but does not isolate whether the cause is
startup/reconfiguration sequencing, reset, reference-clock behavior,
electrical compatibility, or another interaction.

The known Gen1 image (`ff7feeba…54ce0`) was then loaded over JTAG and only the
PCIe1 root port was rescanned. The endpoint returned at x1/2.5 GT/s, and a new
read-only BAR0 capture succeeded with hash
`ef0227052c9fa53539d5aaaaf66004d86e786a4ace19669954d00e0adafa3461` (same
bytes as the earlier recovered capture). The Adaptec remained bound and
`<host-storage>` remained mounted throughout; no reboot, flash write, or
EEPROM write occurred. At that checkpoint, the live state was Gen1 x1. The platform still
reported degraded PCIe health because the raw `dlup` indicator disagrees with
L0 plus active-lane status.

The LED probe image was loaded after the earlier Gen1 recovery, but was
superseded by the reviewed Gen1 reload and fresh BAR0/BAR2 reads recorded
above. It is not the current live image. The Adaptec and its mount remained
intact throughout.

## Next dependencies

1. Resolve PCIe status and training from captured HIP state: the Gen1 card
   repeatedly reports LTSSM L0/lane 0 active but raw `dlup=0`, while BAR
   transactions answer; the vendor-pattern Gen2 x1 image failed to train
   despite positive timing. Compare the reference project's HIP reset and
   reconfiguration sequence against the fitted Gen1 and Gen2 builds, then
   capture LTSSM/reset/PLL/reconfiguration state on the Gen2 candidate before
   another change. Preserve the known Gen1 recovery image and Adaptec path.
   Direct-HIP Gen2 x8/x1 failures are not conclusive for the vendor startup
   pattern.
2. Extend the lab driver only after product identity and MMIO semantics are
   selected; add serialized event draining and lifecycle handling, then verify
   reset, removal and cold-boot recovery while preserving the Adaptec path.
3. Connect the card-resident DDR qualification/page-health service and its
   allocator, runtime retirement and data-loss reporting; replace `WAIT_DDR`
   ties with synchronized manager status.
4. Implement the Linux ownership/interrupt/DMA/recovery path, including address
   widths beyond the diagnostic translator and Gen2 characterization.
5. Integrate QSFP, telemetry, clocks, settings and GPIO against the whole-card
   contract; retain the USB/JTAG boundary and unavailable-state semantics.

All hardware loads and live tests remain separate from ordinary checks and
builds. Persistent flash/EEPROM programming remains excluded from exploration.

## Initial read-only Linux control driver smoke — 2026-10-14

`host/linux/catapult-control/catapult_control.c` is a read-only driver for the
experimental `1172:0001`, class `0xff0000`, ABI 0.2 bring-up image. It validates
the header and 4-KiB non-prefetchable BAR0, claims the function, and exposes
health, image ID, page counts and event counters as read-only sysfs values. It
does not enable bus mastering, allocate interrupts, acknowledge events, or
start DMA. It is not suitable for a product identity or final host interface.

`make platform-driver-build` compiled the module against Linux
`6.12.90+deb13.1-amd64`; the generated `.ko` SHA256 was
`9b6287e1935b78df67819e69cecc0db17f36bc740758c6bbef6727c1d012a993`.
The separate live bind test found `0000:02:00.0` unbound with PCI command
`0x0000`, BAR0 at `0xfb708000` for 4 KiB, and the Adaptec volume mounted.
While bound, Linux set command to `0x0002` (memory decode enabled, bus
mastering disabled). Sysfs returned ABI `0x00000002`, image `0x02000001`,
health `0x00000101` (`WAIT_DDR`, control ready), zero usable/bad pages, two
events, and zero dropped/rejected events. The driver was unbound and unloaded;
the updated cleanup restored PCI command to `0x0000`, BAR assignment was
unchanged, the endpoint remained enumerated, and `<host-storage>` remained
mounted. No BAR write, DMA, interrupt, JTAG reload, reboot, flash write, or
EEPROM write occurred.

This initial module proved read-only bind/read/unbind behavior. It was later
extended with a serialized event consumer and optional MSI request.

## Earlier single-vector MSI setup test (superseded) — 2026-10-14

The current `catapult_control.c` requests exactly two MSI vectors so the event
source mapped to IRQ number 1 can use vector 1; it never enables bus mastering.
It serializes card-queue reads and full-width sequence acknowledgments, stores
the latest eight acknowledged records in a read-only sysfs `event_log`, notifies
userspace for `poll()`, and counts history overwrites. A 250-ms delayed-work
watchdog drains as a fallback and remains active while MSI is requested. An IRQ
drain error disables that vector and leaves polling active. At the time of the
live MSI test, the driver validated the exact prototype identity and ABI 0.2.
The current driver targets ABI 0.3 and adds the guarded event self-test. Reset exclusion, hot
removal recovery, DMA, and product identity remain outside this lab module.

**CONFIRMED on this card:** before the first bind, BAR0 showed two startup
events (sequences 0 and 1), no drops/rejections, and PCI command `0x0000`.
Binding enabled MSI with two messages (`Count=2/4`) and registered the named
`catapult-event` line for vector 1 while keeping Bus Master off. The interrupt
handler count and `/proc/interrupts` count remained zero while the two records
already pending before MSI setup were present. The watchdog then drained both;
the sysfs history contained their exact sequence/timestamp/metadata/payload
words, and hardware drop/rejection counters remained zero. Thus queue ownership,
sequence acknowledgment, host history, and the polling fallback work on the
live card. **MSI delivery remains unverified:** no event was generated after
the vectors were enabled. A second empty-queue bind reported
`msi-requested+watchdog-poll` and zero interrupt count. Unbind disabled MSI,
restored PCI command `0x0000`, kept bus mastering off, and preserved the Gen1
link and mounted Adaptec volume. Evidence is in
`build/live-platform/gen1-event-msi-driver-test.txt` and
`build/live-platform/gen1-event-final-driver-bind.txt`; module build output is
under `build/platform-driver.Nw5l1q/` and `build/platform-driver.J8cHfv/`.

## Earlier ABI 0.3 x1-HIP candidate (superseded) — 2026-10-14

The health-change producer only emitted records during startup, before the
Linux driver requested MSI. ABI 0.3 adds a guarded event self-test at `0x320`:
the exact full-word key `0x54534554` is accepted only when the queue is empty,
and produces a diagnostic type-`0xfe` record with payload `0x45565454`. The
read-only accepted-request counter is at `0x324`. The lab driver exposes this
as a root-only `event_test` sysfs write and checks that the request was
accepted. It continues to keep bus mastering disabled and polling active.

The updated RTL test covers valid, invalid-key, partial-write, queue-busy,
interrupt-level, event-content, and acknowledgment behavior in Icarus and
Verilator. The ABI decoder, bounded host event tests, PCIe reader admission
tests, and kernel module build also pass. The fixed `make check` validation
passed with exit code 0.

The Gen1 x1 candidate at
`build/pcie-x1.5la4GW/quartus/platform.sof` has SHA256
`2ab45644a4b6778c3c6783fd87ef1a4430cbff6639d33ec26354eca4dadced44`.
Quartus 25.1 completed with zero errors and 166 warnings. Worst four-corner
slacks: setup +2.295 ns, hold +0.056 ns, recovery +4.088 ns, removal +0.101 ns,
minimum pulse width +0.400 ns. Fit reports 5,286 ALMs, 7,870 registers,
136,832 block-memory bits, 21 RAM blocks and no DSP blocks. The design is not
fully constrained; Quartus also reports 454 MLAB-backed RAMs with power-up
behavior caveats and connectivity warnings in 22 generated-IP hierarchies.
The event RTL adds no board pins. This is build and simulation evidence only:
the candidate is not loaded and post-setup MSI delivery remains unverified.

Before a live attempt, the candidate and known Gen1 recovery SOFs were hashed;
the JTAG chain reported the expected Stratix V IDCODE `0x029070DD`. PCIe1 was
enumerated at Gen1 x1 with memory decode, bus mastering, and MSI disabled; no
Catapult driver was bound. The Adaptec remained at x8 with its RAID filesystem
mounted. The root port's `SDES` and `RxErr` status bits were already sticky
before this candidate, so post-load comparison must treat them as a baseline.
The next separately reviewed hardware step is a volatile JTAG load, endpoint
rescan on PCIe1 only, BAR0 ABI 0.3 validation, then the controlled event test.
The known Gen1 recovery SOF remains
`build/pcie-x1.yZZJJn/quartus/platform.sof` (SHA256
`ff7feeba8fb27746f415aa3816d13be4802ccb391214556ef2e29051ea054ce0`). No
configuration flash, EEPROM, or machine reboot is part of this test.

## Earlier ABI 0.3 two-vector MSI diagnosis (superseded) — 2026-10-14

**CONFIRMED in generated design output:** `platform_control.event_irq` enters
Qsys IRQ receiver 1; `pcie_x1_irq_mapper.sv` drives that receiver directly to
`sender_irq[1]`; `pcie_x1.v` connects the vector to HIP `RxmIrq_i`. The lab
Linux driver allocated MSI vectors 0 and 1 and registered separate diagnostic
handlers for both. Linux assigned IRQs 36 and 37, and the endpoint reported
MSI enabled with two messages allocated (`Count=2/4`).

**CONFIRMED on this card:** a fresh ABI 0.3 event self-test advanced the
accepted-event sequence from 4 to 5 and queued type `0xfe`, payload
`0x45565454`. At 30 ms both vector counters and `/proc/interrupts` remained
zero while the event was still queued. The 250-ms watchdog then drained and
acknowledged it; event count returned to zero, the read-only host history
contained sequence 4, and hardware drop/reject counters stayed zero. The test
was repeated after briefly setting BME; that also produced no interrupt. BME
was cleared afterward. The current PCI command is `0x0402` (memory decode on,
BME off, INTx disabled), the FPGA remains Gen1 x1, and the Adaptec remains Gen1
x8 with `<host-storage>` mounted.

This confirms that event generation, BAR writes, host queue drain and polling
work, while MSI delivery is absent for this loaded image and test path. It
rules out choosing the wrong one of the two allocated Linux vectors. The
source-level route is consistent, but the signal at the live HIP boundary has
not been observed; the cause could still be in HIP configuration, message
semantics, or host-side programming. Next inspect the generated HIP MSI
parameters/configuration and find a safe way to observe `RxmIrq_i` at the HIP
boundary before changing the event RTL. Keep BME off and retain polling.

The loaded image is
`build/pcie-x1.yBVutT/quartus/platform.sof`, SHA256
`5e14db81af3c382f223de9ebe19e480c27ac2ff79acfea634decfbd9f40835a2`.
The two-vector live capture is
`build/live-platform/abi03-msi-two-vector-test.txt`, SHA256
`d2ceef16df2e51d97338148dd73074dd258345293848df0c5e037b30dfeecfad`.


## ABI 0.3 MSI source enable and message-0 operation — 2026-10-14

The two-vector test established that event creation and the host polling path
worked, but neither MSI vector fired while the HIP source mask was reset to
zero. Inspection of the Quartus-generated PCIe logic found two separate
controls: HIP `RxmIrq_i[1]` is a status/source bit, and generated `MsiNum_o` is
constant zero in this integration. The source enable is HIP CRA register
BAR2+`0x50`; event status is BAR2+`0x40`. A live read during the test event
returned status `0x2` and enable `0`, then status returned to zero after the
sequence-checked acknowledgment.

The lab driver now requests one MSI vector (message 0), reads and saves the HIP
source mask, enables source bit 1, verifies the existing DMA engine is idle
(status idle, addresses and length zero, reset control `0x84`), then enables
BME. It restores the original HIP mask and clears BME on unbind. The event
watchdog remains active. Three consecutive ABI 0.3 test events each advanced
the sequence, raised vector 0 exactly once, drained into the host history, and
left the queue empty. No new drops or rejects occurred; a cumulative reject
count of 2 was already present from the preceding two-vector diagnostic test.

A bind/unbind cycle independently confirmed restoration: after unbind BME was
off, HIP source mask was zero, and DMA control remained `0x84`; rebinding
returned the working state. At that checkpoint, the tested image was live at
Gen1 x1 with the lab driver bound and BME enabled only after the idle check.
The Adaptec remained x8 and mounted. Evidence: `build/live-platform/abi03-msi-enabled-source1-test.txt`
(SHA256 `4a05aa59bd6ab61f2e13f11e29723bafde16d4e0ddc2e580424f4adf8b563e7a`),
`build/live-platform/abi03-msi-three-event-repeatability.txt` (SHA256
`b7f570ba4bcf5bb1a1b855ae8115c3aa4ff17643822e2559e5846f6b6f4573b0`), and
the rebuilt lab module `build/platform-driver.DPBnhY/catapult_control.ko`
(SHA256 `37ab63bf2a07df5778df464529e00f6e3046735e09e32ea36ac16adaf211accd`).

## JTAG reload and host-freeze incident — 2026-10-14

### FT232H host driver setup

The board's FT232H enumerates as USB `0403:6014`, product `Single RS232-HS`.
The Linux `ftdi_sio` serial driver claims its only USB interface by default,
which prevents Quartus from opening it as an MPSSE JTAG adapter. The prior
local udev rule matched both device and interface events and formed the driver
unbind name by appending `:1.0` to `$kernel`; on an interface event that name
was malformed, and a device event could run before serial-driver binding.

The host now installs [`host/udev/98-catapult-ftdi-mpsse.rules`](../host/udev/98-catapult-ftdi-mpsse.rules).
It waits for the `bind` event, matches only USB interface `00` with VID:PID
`0403:6014` and driver `ftdi_sio`, then unbinds using the exact interface
kernel name. This leaves other FTDI devices alone. The distribution's
OpenOCD udev rule supplies USB-node permissions; the local rule does not grant
world access. The rule and driver behavior were tested on this host by
observing the kernel/udev bind event, installing the rule, and triggering that
event; post-bind verification is recorded with the change. Reapply after
udev/driver changes with `udevadm control --reload-rules`; the rule also runs
on later binds after boot.

**CONFIRMED on this host:** the FT232H was bound to `ftdi_sio` at boot and the
previous rule did not detach it. The replacement matched the post-bind event
and released it. `lsusb -t` now reports no serial driver for that interface,
`/dev/ttyUSB0` is absent, and the USB device node is `root:plugdev` mode 0660.
Quartus `jtagconfig` sees `JTAG-MPSSE-Blaster [00 Single RS232-HS]` and device
IDCODE `029070DD` (`5SGSMD5K1`). This verifies the adapter is usable for JTAG;
no programming command was run during this driver check.

**CONFIRMED on this card:** the reviewed ABI 0.3 SOF
`build/pcie-x1.yBVutT/quartus/platform.sof` (SHA256
`5e14db81af3c382f223de9ebe19e480c27ac2ff79acfea634decfbd9f40835a2`) was
loaded through the MPSSE JTAG chain using only the SRAM configuration
operation. Quartus reported `Configuration succeeded`; transcript:
`build/live-platform/abi03-reviewed-volatile-load.txt` (SHA256
`9ec9fa12393e7aaa6511c2e26dcbb0f2586170c0608c7b2d5094e4618538e956`).
Configuration flash and EEPROM were not selected.

Afterward, the PCIe function remained listed but BAR0 did not answer the lab
driver's probe. A PCIe1-only function removal and root-port rescan re-enumerated
the endpoint and reassigned BAR0/BAR2. The driver then logged MSI setup `-EIO`
and five event-poll `-EIO` errors. Persistent kernel logs stop after those
errors; the machine was forcibly rebooted at about 14:48:35. At the first
post-reboot inspection, PCIe1 enumerated as Microsoft `1414:b101` at Gen2 x1,
with PCI command `0x0000`, while the Adaptec remained bound and its filesystem
mounted cleanly. The active FPGA image was unidentified at that point. The
previous boot has no orderly shutdown record;
the root filesystem journal recovered. `/sys/fs/pstore` is empty, and logs
contain no kernel panic, Oops, lockup, MCE, or AER diagnosis.

**UNKNOWN:** the logs establish a close sequence, not causality. The rescan and
failed BAR accesses are the leading suspects; a PCIe HIP recovery defect, Linux
root-port/device recovery bug, another host fault, or unrelated hardware fault
remain possible. Do not bind the polling driver or repeat a root-port rescan
after BAR access fails without first gating driver matching and separating
config-space/link checks from BAR validation. PCIe recovery acceptance requires
bounded failure handling, BME/interrupt containment, verified config and BAR
reads before driver restoration, and proof that the Adaptec and host access
remain available. A guarded post-reboot revalidation follows.

## Guarded ABI 0.3 PCIe1 revalidation after reboot — 2026-10-14

Preflight confirmed PCIe1 unbound with command `0x0000`, JTAG IDCODE
`0x029070DD`, an active root-port Gen2 x1 link, the Adaptec mounted on another
root port, and the PuTTY route still using `eth0`.

The reviewed image `build/pcie-x1.yBVutT/quartus/platform.sof` (SHA256
`5e14db81af3c382f223de9ebe19e480c27ac2ff79acfea634decfbd9f40835a2`) was
loaded with Quartus 25.1's SRAM `P;...sof@1` operation. The Programmer log is
`build/live-platform/recovery-abi03-volatile-load-20261014.txt` (SHA256
`b91239a8d3dd5f5a97a696f1337d056c76af1453170f1e1b36b5414c88f176b1`). No
flash or EEPROM operation was selected. Linux retained the old Microsoft
`1414:b101` record and zeroed BARs after configuration, so only function
`0000:02:00.0` was removed and only upstream port `0000:00:03.0` rescanned.
The lab driver was absent throughout. Linux rediscovered `1172:0001`, assigned
BAR0 `0xfa008000` (4 KiB) and BAR2 `0xfa000000` (32 KiB), and left command
`0x0000` with no driver bound.

`scripts/read-platform-pcie.py` now supports an explicit temporary-memory-decode
mode. It verifies identity, BAR aperture, parent window, no driver and BME off;
sets only PCI memory decode; captures the BAR; then restores and verifies the
exact original command word. Its fake-sysfs tests cover success, bad contents,
bus-master refusal and restoration after successful and failed captures. The
live read decoded ABI 0.3, image `0x02000001`, `WAIT_DDR`, two startup events,
and zero drops/rejected acknowledgments. Capture SHA256 is
`33bc42b7c247026c6c84da1cf04be5273bfe6c085d82bdc26cae7003af402077`; the
live transaction transcript is
`build/live-platform/recovery-abi03-live-bar0-20261014.txt` (SHA256
`12ab8f6edb27b885d08e5d957bf21858d4782cdf968b57f5e18ae3cd246b561b`).
PCI command returned to `0x0000`; bus mastering was never enabled. The root
port reports Gen1 x1 and active link; its `RxErr+` predated this load, while
`SDES` was clear before and sticky after the reconfiguration link transition.
The endpoint advertises `LLActRep-`, so its raw `DLActive-` is not meaningful.
The platform's raw HIP `dlup=0` still makes its PCIe capability degraded. This
revalidates BAR0 through an unbound, guarded path, not driver recovery or the
cause of the earlier host freeze. `make check` passed after adding the
temporary-decode path; it does not touch hardware.

## Lab-driver MMIO fault containment — 2026-10-14

Source review found that the event watchdog logged a failed BAR access and
continued polling every 250 ms. The lab driver now treats an all-ones BAR read
or posted-write flush as a terminal MMIO fault for that bind: it latches the
fault under the serialized access path, rejects subsequent BAR operations,
stops scheduling the event watchdog, disables the requested MSI vector, and
clears PCI bus mastering through configuration space. It does not attempt
further MMIO or try to recover the endpoint in place. A clean unbind/rebind or
explicit PCIe recovery procedure is still required.

The host-only `make platform-driver-build` compiled this version against
`6.12.90+deb13.1-amd64`; output is
`build/platform-driver.wUq5qf/catapult_control.ko` (SHA256
`668279eebbeac7bbef103302eb2d9d2854c624cb72fdec83e2b485326361749d`). The
portable `make check` suite also passed. This is build/simulation evidence only:
the module was not loaded and the fault path was not injected on hardware. The
earlier host freeze remains **UNKNOWN** in cause; fail-stop behavior reduces
repeated driver traffic after a detected MMIO fault but cannot prove that an
individual PCIe read itself will return instead of stalling the host. Runtime
fault injection, removal/reset recovery, and system stability still require
separate validation.

### Host-only fault-policy test follow-up — 2026-10-14

The policy decisions now live in
`host/linux/catapult-control/catapult_control_fault.h`, shared by the driver
and `tests/test-pcie-fault-policy.c`. `make check` compiles that test with
`-Wall -Wextra -Werror` and verifies all-ones detection, containment-action
selection, exactly one IRQ-disable decision, and poll termination. Review also
found that the IRQ-thread error branch could disable a vector a second time
after the MMIO fault latch had already done so; that duplicate disable is now
avoided. The revised module builds as
`build/platform-driver.Xaeksv/catapult_control.ko` (SHA256
`69dd703f3c9606e943f978498b90dbbe8ce9a2877b7902d1a0fb8f36aea5de90`). It
remains unloaded. These checks validate host-side policy only; PCIe config
access, actual BME containment, stuck-MMIO behavior, and endpoint recovery
still require separate evidence.
