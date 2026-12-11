# Card-resident DDR reliability service

## Card-side application loss/replacement example — 2026-10-19

**CONFIRMED in paired simulation:** the [memory lifecycle example](DDR_MEMORY_LIFECYCLE.md)
uses the actual multi-client service and retirement manager. It holds a
page/generation/reason loss record, consumes the fatal response before the
retirement barrier drains, waits for application acknowledgement plus matching
retirement commit, allocates a different healthy page and reinitializes/verifies
its disposable state. The independent control allocation survives. Tests cover
both acknowledgement/commit orders, retired-page rejection, repeated loss to
exhaustion and unflagged corruption. Fatal EMIF status0xf now returns zero
payload while preserving status/page. This is source/simulation work; physical
DBE injection and integration in the accepted board image remain unqualified.
Allocation free, global session identity and scrub policy remain open.


## ABI 0.6 live bad-page map repeat — 2026-10-15

**CONFIRMED on this card:** the currently running ABI 0.6 image reports
`READY`, memory-enabled/degraded, 1,048,573 usable pages and three bad pages.
The guarded reader scanned all 1,048,576 entries while PCIe1 was unbound and
BME stayed off. The card-wide bad-page count was three both before and after
the scan, and the bitmap identifies `0x7be1e`, `0x7c13e`, and `0x7c7ef`; SHA256
is `a9effae49d3277687ec94e2ad3e9f15c4cc9f229bce9973c71f870a69b4f4e74`. This
repeats a previously observed three-page map. Other starts have reported two
bad pages, so stable bad-cell identity across startup remains **UNKNOWN**.

The utility writes only the volatile map-selector register, restores its prior
selector and PCI command word, and reads no DDR payload. BAR0 captures taken
before and after the scan were byte-identical (SHA256
`6b4bc8729dd88118a4df6372334c42935b6a7631adfd430a7a5f6b72afe3925f`). The
map and metadata are in `build/live-platform/active-abi06-bad-pages-20261015.*`;
full PCIe/JTAG/host state is in [STATUS](../VALIDATION.md).

## Seed-4 reload, startup qualification and full-map read — 2026-10-15

**CONFIRMED on this card:** the seed-4 ABI 0.5 composite was reloaded to FPGA
SRAM only after PCIe1, JTAG, RAID-mount and SSH-route safety checks. Startup
qualification reached `READY`, application-ready and memory-enabled/degraded,
with 1,048,573 usable pages and three bad pages. A full guarded indexed-map
read matched the reported count and returned `0x7be1e`, `0x7c13e`, and
`0x7c7ef`; the 128-KiB bitmap SHA256 is
`a9effae49d3277687ec94e2ad3e9f15c4cc9f229bce9973c71f870a69b4f4e74`. This
exact map was observed in an earlier three-bad-page startup, while other runs
of the same image reported two pages. That repeat is evidence for those two
observed startup maps only; persistent bad-cell identity, cause, and
cross-start stability remain **UNKNOWN**. The query changed only the volatile
BAR page selector, restored the selector and PCI command, and wrote no DDR
data. Three ready BAR0 captures were byte-identical. The PCIe DMA window
remained invalid and idle, so this does not establish physical PCIe-to-DDR
traffic. See [STATUS](../VALIDATION.md) for SOF, load transcript, BAR capture and
bitmap hashes.

## Per-client allocation ownership guard — Quartus seed-4 build and live client-0 check — 2026-10-15

The shared multi-client service now records the recipient of each successful
allocation in a synchronous page-owner RAM. Because pages are granted from one
monotonic frontier and never freed, the allocator frontier is also the valid
range: requests at or above it return error 4 without consulting uninitialized
RAM contents. A request below the frontier is authorized only for the recorded
client; a mismatch returns error 6 and issues no DDR command. Authorized
requests continue through the existing bad-page and ECC/retirement path.

The accepted-request mux stays active through the owner lookup and any local
rejection, so retirement still waits for the client to accept its response. If
a retirement barrier begins during the lookup, the guard returns error 3
(`RETRY`) rather than issuing a new DDR command. The two-client service test
proves a client-1 grant can be used by client 1, client 0 cannot access that
page, an unallocated page fails closed, and the existing retirement/DBE cases
still pass.

**CONFIRMED by Icarus and Verilator (`make check`):** rightful-owner access,
wrong-owner rejection before DDR issue, unallocated/out-of-range rejection,
retirement during lookup, and the existing runtime ECC/DBE path pass in both
simulators.

**CONFIRMED by Quartus Prime Standard 25.1 and on this card:** the owner table
is included in the full composite seed-4 image and maps as 247 M20Ks across the
design. The image was loaded to FPGA SRAM only; startup reached `READY` and
client 0 completed the bounded allocate/write/read smoke through the owner
guard. A full read-only map scan reported two bad pages and matched the
card-wide count. See [STATUS](../VALIDATION.md) for the SOF, fit, timing, live capture,
and bitmap hashes. Client 1 remains tied off; there is no host allocation ABI,
PCIe-to-DDR data transfer, or live cross-client rejection test. Static timing
signoff is still open: the four-corner DDR core table has positive setup/hold,
but the full report is not completely constrained and retains its detailed
`-0.428 ns` DQ output path.

## Fair per-client allocator grant routing — simulation — 2026-10-15

`ddr_multi_client_memory_service` now arbitrates allocation requests from its
clients round-robin and retains each accepted request's client until its
allocation response is consumed. The grant-valid vector is one-hot, and a
backpressured response keeps both its recipient and page stable. The existing
two-client service test covers simultaneous requests, unique consecutive
pages, response backpressure, and handoff to the waiting client, alongside the
existing access, ECC, retirement, and client-drain checks.

**CONFIRMED in Icarus and Verilator (`make check` at that checkpoint):** the
multi-client allocation and DDR service tests passed, including the two-clock
runtime DBE and PCIe event integration test. At that checkpoint grant routing
did not record page ownership; the follow-on ownership guard above now does so
in RTL and simulation. The clients continue to share the global monotonic
allocation frontier. The PCIe-facing service client remains tied off in the
composite, with no host allocation API or physical PCIe-to-DDR transfer.

The matching ABI 0.5 composite was Quartus-built and SRAM-loaded on the
development card. It reached `READY` with 1,048,573 usable pages and three bad
pages; a full map read found `0x7be1e`, `0x7c13e`, and `0x7c7ef`. This confirms
the existing active client-0 startup and bounded DDR smoke path still complete
after the interface change. It does **not** exercise client-1 grant routing or
the later per-client ownership guard; see [STATUS](../VALIDATION.md) for build and
live evidence.

## Allocated-page frontier hardening and live composite reload — 2026-10-15

**CONFIRMED by Icarus and Verilator simulation:** the shared application
memory service exposes the allocator's next ungranted candidate page. The
access guard now rejects an in-range healthy request at or beyond this frontier
with error code 4, before map lookup or DDR issue. Allocated pages continue to
be checked against the bad-page map, so runtime-retired pages are denied. Tests
cover frontier progression/exhaustion, non-power-of-two range handling, and
the composed service rejection. This is a global monotonic pool boundary, not
per-client ownership or a host allocation API; pages are not freed.

**CONFIRMED on this card:** the updated ABI 0.5 composite reached `READY` after
volatile SRAM configuration, with 1,048,574 usable pages and two bad pages.
The integrated bounded client completed its allocated-page read/write smoke.
The current top-level status does not expose the allocation frontier or the
guard's error code, so the healthy-but-unallocated rejection is simulation-only
for now. A full BAR0 map scan returned two pages (`0x7be1e`, `0x7c7ef`) and
matched the card-wide bad-page count. The exact SOF, live capture hashes, load
transcript, PCIe recovery and host-continuity evidence are in [STATUS](../VALIDATION.md).

PCIe DMA remains outside this reliability result: the host selector is not
connected to an allocator-owned grant table or to the production AFI service.
Do not infer physical host-to-card DDR traffic from this build, startup scan,
or bounded local smoke.

The reusable demonstration target is a self-contained FPGA system, not a host
script that happens to inspect DDR. The FPGA must qualify its own memory before
the application uses it, keep an addressable record of unhealthy pages, monitor
ECC while the application runs, and expose enough status for a host to inspect
and control the card. The same service should be reusable by later designs.

## ABI 0.4 full bad-page map — live validation — 2026-10-15

**CONFIRMED on this card:** after a reviewed volatile load of the ABI 0.4
image, the startup qualifier reached `READY` and the application memory gate
opened in degraded mode. BAR0 reported two retired 4-KiB pages and 1,048,574
usable pages. The host-visible indexed map query returned page 0 as good; the
host utility then read all 1,048,576 entries twice. Both scans bracketed the
same card-wide bad-page count (2), found exactly two set bits, and produced
byte-identical 128-KiB maps. The bad page indices for this configuration
session are `0x7be1e` and `0x7c13e`; the bitmap SHA256 is
`7998ceb1befb14fab05dd1a4c42c3703c72592898884d9b6c6ea3231b8669ab0`.

This confirms the ABI 0.4 read path and map export for one configuration
session. A prior session reported three bad pages, so recurrence and identity
across reconfiguration or cold boot remain **UNKNOWN**. The scans do not
exercise runtime retirement, corrected-error accounting, scrubbing, or data
recovery. The page-query register is a read-only map lookup selected through a
volatile BAR selector; the utility requires BME off, restores its selector and
PCI command state, and performs no DDR data writes. Full load and host-state
evidence is recorded in [STATUS](../VALIDATION.md).

## PCIe DMA beat conversion — RTL prototype

`ddr_dma_client_adapter.sv` defines the AFI-side conversion for one
byte-addressed 64-bit DMA beat: it resolves the logical 4-KiB page through an
external ownership lookup, selects one of eight 64-bit lanes in a 512-bit DDR
word, and submits the translated request through the existing DDR client port.
It rejects misaligned and unowned accesses before DDR and preserves the DDR
service's error field. **CONFIRMED by Icarus and Verilator simulation in
`make check`:** all eight write/read lanes, byte enables, page translation
through the maximum page, alignment/ownership rejection, DDR error
propagation, lookup/DDR stalls, startup gating, and response backpressure pass.

This is not yet connected to the PCIe DMA masters or the composite top. PCIe to
AFI clock crossing, burst handling, a real owned-page table/allocation API,
Qsys integration, sustained throughput, and live host-to-DDR transfer remain
**UNKNOWN/UNVERIFIED**. The adapter alone is not evidence of PCIe DMA operation.

`ddr_dma_client_cdc.sv` adds a separately simulated one-request bundled-data
mailbox between PCIe and AFI clocks. **CONFIRMED by Icarus and Verilator in
`make check`:** it holds request and response payloads under backpressure,
cancels mailbox state on either reset, drains a late destination response, and
allows a clean new request afterward. It does not abort a DDR operation already
accepted at the destination; following PCIe reset, the host must treat the
operation's target page and completion state as unknown. The mailbox remains a
correctness prototype; production throughput needs multiple outstanding
requests or streaming queues, and timing constraints/integrated CDC validation
remain open.

`ddr_dma_avalon_bridge.sv` is the corresponding PCIe-clock single-beat Avalon
front end. **CONFIRMED by Icarus and Verilator simulation in `make check`:** it
does not accept a write until the DDR response arrives, returns successful
reads with `readdatavalid`, and zero-fills failed reads while latching the DDR
error code. This catches data errors in the bridge model; the sticky status is
not yet attached to a BAR or event. An optional Quartus 25.1 Qsys probe now
connects the target to both stock DMA masters in a 4-KiB window; generated HDL
inserts a burst adapter and command mux. This is generation evidence only: the
target conduit is not connected to the DDR service, the aperture is not a
full-memory mapping, and runtime burst behavior is not verified. Full-aperture
mapping needs window/descriptor translation because Qsys treats a 32-bit
target as the entire DMA address space and overlaps the HIP host window.

**CONFIRMED by Icarus and Verilator simulation only, ABI 0.5:** the optional
no-burst target now has a fail-closed 4-KiB aperture. BAR0 selector `0x334`
chooses the logical DDR page; the target combines it with the local 12-bit
offset, and the existing page-ownership lookup rejects unowned pages before
memory access. `0x338` reports active, busy, and rejected configuration state.
The aperture becomes invalid immediately when platform memory readiness drops.
Tests cover an invalid selector, a valid page round-trip, unowned-page
rejection, and selector stability while a beat is asserted or outstanding.
Quartus 25.1 Qsys generation confirms the target and burst adapter can be
generated together. This is still generation/simulation evidence only: the
target conduit is not connected to the production AFI client fabric, the host
DMA engine can have gaps between beats, and the Linux driver must prove it has
drained both DMA directions before changing page selection. Physical PCIe DMA
to card DDR, burst behavior, and recovery remain **UNVERIFIED**.

## Runtime DBE containment and page retirement — 2026-10-14

The startup-qualified memory service now also has a runtime uncorrectable-read
path. The access guard holds the affected page number with the DBE response,
returns the original error to its client, and stops admitting later requests
while the fault waits for the retirement manager. The manager requests
retirement from the existing allocator/map service only after accepted work has
drained, checks that completion names the same page, and times out fail-closed.
A manager failure gates platform readiness. Retiring the page contains future
accesses; an application still needs a replica or checkpoint to recover data
already lost to an uncorrectable error.

The generated EMIF presents its single DBE status bit as `4'hf` on
`avl_rdata_error`; the current runtime classifier uses that exact encoding.
Other encodings and whether events can coalesce under sustained traffic remain
**UNKNOWN**. Corrected SBE accounting, address capture, scrub, and data
recovery are not implemented by this runtime path.
The top level packs each completed retirement as an event with metadata
`0x00010202` (type 2, DDR source 2, degraded severity 1) and the exact 20-bit
page index in the payload. The PCIe event window can therefore report the
retired page. `tests/platform_runtime_retirement_event_tb.sv` composes the
multi-client DDR service, runtime manager, asynchronous mailbox, and PCIe event
registers. It instantiates the production-size 1,048,576-page bitmap with
20-bit page addressing, allocates through page `0x00010`, and injects a DBE at
that page's EMIF response. It confirms the owning client receives the error
and retirement waits for response acceptance, then checks the page-map update
and exact page payload through host acknowledgment in both Icarus and
Verilator. A separate production-map simulation covers page `0xfffff`; the
composed DBE route at that maximum address has not been tested. A live runtime
DBE is still needed to confirm this route on the card.

**CONFIRMED in Icarus and Verilator simulation (`make check`):** an injected
runtime DBE is returned to the owning client, retirement is held until response
drain, the fault page is retired, and a later request to it gets the ordinary
bad-page response. The specific check runs in
`tests/ddr_multi_client_memory_service_tb.sv`. A separate manager test confirms
retirement-request and completion timeouts, mismatched-page completion, latched
failure, and reset-only recovery in both simulators; it is included in
`make check`.

**CONFIRMED by Quartus 25.1:** the integrated SOF with the manager completed
Analysis and Synthesis, Fitter, Assembler, and Timing Analyzer with zero errors
and 301 warnings. It uses 17,156 ALMs, 26,301 registers, 183 RAM blocks,
2,476,152 block-memory bits, and one DSP. Tightest reported setup/hold slack
is +0.272 ns / +0.019 ns. The design remains not fully constrained, including
ignored PCIe clock assignments and MLAB power-up warnings; this is not timing
signoff. Reports are under `build/catapult-diag.lhk4Xx/`.

**CONFIRMED on this card:** the matching SOF was loaded through volatile JTAG
SRAM configuration only. A first BAR snapshot caught startup in `QUALIFY`; a
follow-up ABI 0.3 snapshot reached `READY`, with memory enabled/degraded,
1,048,574 usable pages and two retired pages. PCI command `0x0000` was
restored, the PCIe function remained unbound, and the Adaptec volume remained
mounted. This proves the startup path and bounded application smoke test ran
with this image. No runtime DBE was induced, so runtime retirement remains
simulation-confirmed and **UNVERIFIED on hardware**. See [STATUS](../VALIDATION.md)
for image and capture hashes.

## Allocated application path live validation — 2026-10-14

The current composite connects full-span startup qualification and bad-page
replay to the production allocator, two-client memory service, page access
guard, generated-EMIF adapter, and a bounded application test client. The
client allocates one healthy page, writes all 64 512-bit words, reads them
back, and fails closed on a mismatch, ECC error, allocation failure, or
timeout. The host-visible `memory_enabled` bit is gated until this test
completes.

**CONFIRMED in Icarus and Verilator simulation (`make check`):** all 64 writes
and reads complete through the adapter despite backpressure. Injected read
corruption and ECC status fail the test and keep readiness gated. The broader
allocator, guard, retirement, replay, supervisor, and full-scan tests also
pass in both simulators.

**CONFIRMED by Quartus 25.1:** the integrated SOF completed Analysis and
Synthesis, Fitter, Assembler, and Timing Analyzer with zero errors and 301
warnings. It uses 17,025 ALMs (10%), 26,206 registers, 183 M20Ks (9%),
2,476,152 block-memory bits (6%), and one DSP. Across four timing models,
reported setup/hold/recovery/removal slack is positive; the tightest setup and
hold values are +0.272 ns and +0.020 ns. DDR EMIF setup/hold margins reach
+0.064 ns and +0.020 ns. The design is not fully constrained: PCIe clock/SDC
assignments are ignored or incomplete, and Quartus reports MLAB power-up
behavior and generated-IP warnings. These reports are not timing signoff. SOF,
compile log, fit report, timing summary, and DDR timing CSV are under
`build/catapult-diag.ebAQVV/`.

**CONFIRMED on this card:** the SOF was loaded to FPGA SRAM only over JTAG.
The ABI 0.3 BAR0 capture reports image `0x02000001`, `READY`, DDR enabled and
degraded, 1,048,573 usable pages, and three retired pages. Since the design
only raises `memory_enabled` after the application test completes, this
confirms the bounded integrated path reached its success gate on this boot.
The ABI does not expose the test's individual completion count or data, so
this does not independently read back the 4-KiB test region from the host.
An earlier boot reported two retired pages; the per-boot fault set is not yet
characterized as stable. Capture and JTAG hashes are in [STATUS](../VALIDATION.md).

This establishes startup page exclusion plus one allocated-page hardware
smoke path. It does not establish sustained throughput, multiple outstanding
requests, PCIe DMA, runtime ECC retirement after startup, scrubbing, remapping,
or data recovery. The two-client interface exists, but the second client is
tied off in this top-level image. Runtime ECC ownership and recovery remain
required.

## Evidence that motivates the design

On this X930613-001 card, five full-capacity 4-GiB March C− tests completed at
666.667 MHz and 533.333 MHz. They repeatedly recorded uncorrectable errors at
three byte addresses, with the same two-bit signatures inside BIST byte lane 21
(`0x11`, `0x84`, and `0x48`). Lowering the clock by 20% did not remove them.
The test also recorded thousands of corrected single-bit errors in region 7.
These are measurements on this card; they do not prove failed DRAM cells or that
other cards have the same fault map.

The fitted design maps the failing logical byte to `memory_mem_dq[40:47]` on
FPGA pads G26, F26, H26, D27, B26, A26, C26 and C27. The independent community
pinout assigns that exact pad group to chip U54, though it calls the byte
`ddr3_dq[32:39]`. This is **COMMUNITY-CONFIRMED routing evidence** and a strong
candidate identification for this card, not a direct measurement of the PCB
traces. Treat U54's byte group as suspect until independently verified. The
pinout and revision caveats are recorded in [the board evidence table](HARDWARE.md)
and [source provenance](../PROVENANCE.md).

The comprehensive BIST performs a destructive March scan, captures ECC events,
and records mismatch addresses, byte lanes and within-byte bit positions. The
earlier region-7 diagnostic top cleared the production-sized bad-page map and
retired mismatch addresses through its Virtual JTAG report. Its successor now
integrates full-span startup qualification with the platform gate and retires
DBE and mismatch pages before enabling memory. The generated EMIF's
`avl_rdata_error` is DBE-only; SBE notification arrives through a separate
sticky interrupt/CSR path. The latest composite also replays the startup map
into a production-sized runtime allocator before reporting memory ready.
The bounded application client now tests an allocated healthy page through the
guard and generated EMIF before memory readiness is exposed. Startup SBE
address/count capture, runtime ECC service, continued client health gating,
scrub and recovery remain open. The separate three-word
candidate still has negative setup and hold slack and was not loaded.

## Startup retires straight into the runtime map — 2026-11-20

The platform top no longer builds the startup qualifier's own bitmap or the
replay below. `ddr_startup_qualifier #(.EXTERNAL_MAP(1))` sends each March
fault to the runtime allocator's retire port, through the same startup/runtime
mux the replay used. The allocator's map ignores a page it already holds, and
its counts feed the qualifier's degraded flag. Startup ends when the March test
is done and its last retirement has completed. This saves 64 M20Ks.
It has passed simulation (both simulators, both
modes); it has not yet run on the card. The replay section below describes the
design that is on the card in images up to gTaqFC.

## Startup bad-page map replay — 2026-10-14

`ddr_startup_bad_page_replay.sv` walks the startup qualifier's complete
1,048,576-page bitmap after the March scan, imports every retired page into the
runtime allocator, and holds platform memory readiness until replay completes.
It reports failure on a lookup/retirement mismatch or bounded timeout. The
composite instantiates the allocator at production capacity. At this replay
checkpoint the allocator had not yet been connected to application traffic;
the later generated-EMIF application-path integration is documented above.

**CONFIRMED in Icarus and Verilator simulation:** the replay test imports two
bad pages from a 16-page startup map, blocks allocations during replay, and
then verifies that allocation skips both bad pages. The simulation is included
in `make check`.

**CONFIRMED by Quartus 25.1 build:** the integrated composite completed all
compile stages with zero errors. Reported four-corner setup slack is
+0.316/+0.369/+0.272/+0.354 ns and hold slack is
+0.104/+0.072/+0.020/+0.035 ns. Quartus still reports incomplete timing
constraints, ignored assignments, and MLAB power-up warnings; this is not
timing signoff.

**CONFIRMED on this card:** a volatile JTAG load followed by a guarded BAR0
read reports `READY`, memory enabled, 1,048,574 usable pages, and 2 retired
pages. This demonstrates startup replay and readiness on this boot. It does
not test allocator grants on hardware, application transactions through the
EMIF, runtime ECC retirement, or data migration/recovery.

## Full-capacity bitmap implementation checkpoint — 2026-10-14

The 4-GiB design uses 1,048,576 4-KiB pages, a 1,048,576-bit bitmap, a
20-bit page address and a 21-bit unique-retirement counter. **CONFIRMED by
Icarus and Verilator simulation:** serial initialization, page zero and the
highest page, a high interior page, healthy/bad lookup, duplicate retirement,
and counter width work at production size. Small-map arbitration, reset clear,
and duplicate behavior also continue to pass both simulators.

The standalone resource wrapper at
`hardware/ddr3_bringup/rtl/ddr_bad_page_map_resource_top.sv` fitted the detected
Stratix V `5SGSMD5K1F40C1` in Quartus 25.1. The implementation uses one M20K
simple-dual-port RAM: 64 M20K blocks (3% of the device), 110 ALMs (<1%), and
77 registers. The RAM stores 1,048,576 useful bitmap bits; the physical block
implementation uses 1,310,720 bits. The reproducible, non-programming target is
`make reference-ddr-map-resource-build`; reports are kept in ignored `build/`
output. This is a resource-only wrapper with no board pins or timing constraints,
so its fit does not establish application timing or board-level integration.

The fit exposed and corrected a real RTL issue: Quartus had treated the
original conditional bitmap reads as asynchronous and rejected the 1-Mi-bit
table as too many registers. The map now uses a registered single read port and
an explicit response state; lookup has a longer bounded response latency than
the previous simulation-only version. The diagnostic top feeds startup
data-mismatch reports into this map, and the composite replays its result into
the allocator before memory-ready. No application client is yet routed through
the allocator, and runtime ECC classification/retirement remains unimplemented.

## BIST mismatch handoff checkpoint — 2026-10-14

**CONFIRMED by Icarus and Verilator simulation:** the comprehensive March BIST
now holds a mismatch event valid with its absolute 26-bit word address until a
consumer accepts it. It stalls on the read-response state under backpressure,
so a later mismatch cannot overwrite an unaccepted one. The simulation links
this stream to the page map, injects six mismatches in one 4-KiB page, checks
that all six events are accepted, and confirms the map retires one unique page
while an adjacent page remains healthy. A forced not-ready interval confirms
that both event-valid and address remain held. The integration test rebases its
small window for practical simulation; the standalone million-page bitmap test
continues to verify production page indexing and bounds.

The testbench establishes lossless simulated handoff under backpressure, and
`ddr3_bist_top` now connects that stream to the full page map. It blocks scan
start until the serial map clear completes, maps `word_address[25:6]` to the
4-KiB page, and includes readiness plus the 21-bit unique count in its
Virtual JTAG report. The map is a startup diagnostic record: no application
client is gated by it and no runtime manager consumes it in the platform. No
new image was programmed. ECC event capture remains on its separate
diagnostic path pending a policy that distinguishes corrected, repeated, and
uncorrectable events.

## Monotonic healthy-page allocator prototype — 2026-10-14

`hardware/ddr3_bringup/rtl/ddr_page_allocator.sv` adds a card-side allocation
interface over the bad-page map. It withholds allocation until startup
qualification and map initialization are both complete, scans candidates in
order, skips retired pages, returns each healthy page at most once, and reports
finite-capacity exhaustion. A retirement for a page already handed to the
application produces a held notice; a full notice slot backpressures further
retirement/allocation activity, and a page retired while its response is
stalled is not granted. The consumer must preserve or restore data before
acknowledging that notice.

The allocator now also exposes a client lookup port against that same bitmap.
It arbitrates its sequential allocation scan and application health lookups
with a one-request round-robin selector, retains the selected response owner,
and leaves retirements to the map's higher-priority path. Sustained retirement
input can therefore delay lookups; the runtime manager must bound and queue
ECC events rather than assume lookup latency is fixed. The access guard can
query the allocator's authoritative map instead of maintaining a second copy;
the top-level connection is still to be built.

**CONFIRMED by Icarus and Verilator simulation only:**
`tests/ddr_page_allocator_tb.sv` exercises pre-qualification blocking, startup
quarantine exclusion, unique sequential grants, runtime retirement notice
backpressure, the stalled-allocation retirement race, simultaneous allocation
and client lookup in both round-robin tie-break orders, a lookup held behind a
retirement, and exhaustion. This is an allocator core, not yet an
integrated application memory path. It has no
free operation, logical-to-physical handle table, application transaction
gate, ECC classifier, scrubber, or data reconstruction. The retirement input
must be driven by a verified card-side error manager; hardware behavior has
not been established. `make check` includes both simulator runs and still
never programs hardware.

`make reference-ddr-allocator-resource-build` also completed Quartus 25.1
Analysis & Synthesis and Fitter on the production 1,048,576-page instance.
**Build-only resource evidence:** the combined allocator and map use 64 M20Ks,
206 ALMs and 175 registers with the shared lookup arbiter and retirement
completion output.
Analysis & Synthesis had zero warnings; Fitter completed with zero errors and
three warnings for unassigned resource-wrapper pins and the missing SDC. The
wrapper now exposes both lookup clients so Quartus measures the arbiter rather
than optimizing it away. No timing or board integration conclusion follows
from this unconstrained resource-only fit. The latest reports are in ignored
`build/ddr-page-allocator-resource.yO4Ecr/`; no SOF was assembled or loaded.

## Application-page access guard prototype — 2026-10-14

`hardware/ddr3_bringup/rtl/ddr_page_access_guard.sv` adds a serialized,
single-outstanding 64-byte application access path for the DDR controller's
512-bit user interface. It withholds new requests until startup qualification
and map readiness, checks the supplied physical page before issuing a read or
write, rejects out-of-range and retired pages, holds commands across DDR
backpressure, preserves returned ECC status, and holds responses until the
client accepts them. A retirement barrier prevents new commands and reports
safe only when the path is idle and the external `all_clients_drained` contract
is satisfied. Requests not yet accepted by Avalon return transient error 3
(`RETRY`); already accepted DDR reads complete normally.

**CONFIRMED by Icarus and Verilator simulation only:** the test covers startup
gating, page bounds, a bad-page write rejection, stalled healthy read and
write commands, backpressured response with ECC status, a retirement arriving
during health lookup, the retry response before DDR acceptance, and waiting
for pending client responses plus the testbench's drain input before
retirement. The production power-of-two page count is handled with an extended
comparison width. `make check` includes the paired simulations and never
programs hardware.

The guard core is not independently a memory service. It now has a shared map
lookup interface on the allocator, and the simulation-only composition below
connects those blocks. Each application client still needs routing through the
service. The generated EMIF interface does not expose a physical write-drain
or queue-empty indication; the abstract quiescence input must not be inferred
from an idle bus or `avl_ready`.

## Composed allocation, access and retirement prototype — 2026-10-14

`hardware/ddr3_bringup/rtl/ddr_application_memory_service.sv` composes the
monotonic allocator, its shared bad-page map and the application access guard.
The bad-page map now returns a page-specific retirement-completion pulse after
either committing a new bit or confirming a duplicate; the allocator forwards
that completion. The composition raises an access barrier as soon as retirement
is requested and keeps it asserted until the map confirms the update. It does
not mistake the input ready/valid acceptance for a completed retirement. A
request in health lookup or stalled before Avalon acceptance returns `RETRY`,
so its client can drain and the retirement cannot deadlock.

**CONFIRMED by Icarus and Verilator simulation only:** the end-to-end test
quarantines a page before startup, allocates a healthy page, starts a DDR read,
and submits runtime retirement while that read is outstanding. Retirement is
held until the data and ECC status reach the client, the client accepts the
response, and the testbench asserts `all_clients_drained`. A second runtime
case raises retirement during health lookup, verifies `RETRY` without a DDR
command, drains that client response, and commits retirement. After bitmap
commit,
the allocated-page recovery notice is present and a new access to that page
returns a bad-page error without issuing a DDR command. The retirement barrier
remains active through the map's write completion.

## Two-client shared-memory service prototype — 2026-10-14

`ddr_multi_client_memory_service.sv` wraps the allocator, guarded access path,
and `ddr_application_client_mux.sv`. The mux accepts a request only when the
service can accept it, chooses requesters round-robin, holds response
ownership through client backpressure, and supplies `all_clients_drained`
from its accepted-transaction state. This prevents an unaccepted queued
request from being counted as an outstanding operation during retirement.

**CONFIRMED by Icarus and Verilator simulation only:** two simultaneous client
requests are serialized in round-robin order; response data and ECC status
return only to the selected client; a held response blocks the next grant;
retirement during the second client's lookup returns `RETRY`, drains that
client, commits its page retirement, and causes later accesses to be rejected.

This is a two-client, single-outstanding correctness prototype. It is not
connected to the generated EMIF, full-span BIST, PCIe DMA, or platform
supervisor, and it does not establish useful throughput. The product path still
needs integrated qualification plus a burst-capable, multi-outstanding fabric
that preserves page checks, response ownership, and retirement barriers.

## Generated-EMIF boundary adapter checkpoint — 2026-10-14

`hardware/ddr3_bringup/rtl/ddr_application_emif_adapter.sv` now specifies the
first concrete boundary from the service's 26-bit, one-512-bit-word requests to
the generated Catapult EMIF Avalon-MM port. It maps active-high
`memory_waitrequest` to the EMIF's active-high `waitrequest_n` ready signal,
passes one-beat burst metadata alongside a request until the EMIF accepts it,
gates commands until
`application_enable`, and preserves read data/ECC responses if access is
disabled after a request has already been accepted.

**CONFIRMED in Icarus and Verilator simulation:** disabled-startup gating,
waitrequest polarity, stalled read, one-beat write/address/data/byte-enable
mapping, rejection of simultaneous read/write, and completion of a read
response after gating is removed. At this historical adapter checkpoint it
was not yet connected to the generated Qsys EMIF, startup BIST/map, supervisor,
or application clients; the subsequent integrated and live test is recorded
in [Allocated application path live validation](#allocated-application-path-live-validation--2026-10-14).

This is still a protocol-level service prototype: `all_clients_drained` is an
integration contract, not a generated EMIF signal. The top level must block
every client and account for outstanding client-visible transactions before
asserting it. Inspection of the Quartus 25.1
generated `system_ddr3_mem` wrapper shows `avl_ready` (the `waitrequest_n`
handshake), `avl_rdata_valid`, and ECC status, but no `writeresponsevalid` or
controller queue-empty output. Intel's Avalon specification defines command
transfer completion at the rising edge where `waitrequest` is deasserted and
defines `writeresponsevalid` as optional ([Avalon Interface Specifications,
2022-01-24](https://cdrdv2-public.intel.com/667068/mnl_avalon_spec-683091-667068.pdf),
sections 3.5.1 and 3.8). Therefore, bus acceptance alone does not prove that a
write has physically drained through the DDR controller.

**INFERRED safety option:** this allocator is monotonic and never reuses a
retired page. If integration blocks every client from issuing new commands to
that page and waits for all client-visible reads/responses to finish, an
already accepted write remains addressed to the retired page and cannot
corrupt a different allocation; a global physical write drain may not be
necessary. This depends on every master passing through the gate and the
no-reuse invariant remaining true. The two-client wrapper enforces the
contract only for requests routed through itself. Integration with the
full-span qualification BIST, generated EMIF, PCIe DMA, startup supervisor,
and any other DDR master remains open, as do ECC event queuing/classification,
replica-based recovery and a production-size integrated fit.

The integrated diagnostic top completed a Quartus 25.1 build-only fit and
assembly for region 7. It uses 12,784 ALMs (7%), 21,620 registers, and 66 RAM
blocks (3% of device M20Ks); the map adds 64 M20Ks over the DDR controller and
diagnostic logic. All four reported DDR core timing corners have positive
setup and hold slack; the tightest core values are +0.128 ns setup and
+0.020 ns hold. Overall design setup/hold worst slack ranges across corners
from +0.269 ns to +0.369 ns and +0.020 ns to +0.105 ns. Quartus explicitly
reports that the design is **not fully constrained** for setup or hold, so
these reports are fit evidence, not timing signoff. Analysis and Synthesis
reported 100 warnings, including generated DDR/IP notices and diagnostic
event-context latch warnings. The fitter reports MLAB power-up behavior and
invalid/ignored assignments; these need review before any hardware test. The
generated SOF remains a build artifact and was not loaded. Its SHA256 is
`e6be8636f91f99515f45fab5ca93a723244d9188f3f704247dcea5877d1c2b53`.
Reports are under the ignored
`build/ddr3-march-region7-diagnostic.VdkBia/` directory.

## Integrated startup qualification and live result — 2026-10-14

`ddr_startup_qualifier.sv` now composes the comprehensive BIST fault stream
with the production-sized bad-page map and platform startup gate. Each read
response with nonzero generated EMIF DBE status or mismatched data emits a
fault address;
the qualifier retires its page and does not enable application memory until
the complete scan and pending map updates finish. `ecc_pause_enable` is held
low in this autonomous path because the integrated top has no EMIF CSR master
to clear the sticky ECC interrupt. A sticky interrupt therefore cannot stop
the scan. The standalone BIST still counts data mismatches separately from
ECC-status faults.

**CONFIRMED by Icarus and Verilator simulation:** a corrected SBE response
with matching returned data and a sticky interrupt does not retire its page. A
DBE-only read status and a data mismatch on two other pages are retired while
that interrupt stays asserted. The scan completes with two unique bad pages
and fourteen usable pages in the 16-page test geometry. Backpressure on the
fault stream is also covered; `make check` passes.

**CONFIRMED by Quartus 25.1:** the corrected whole-card composite completed
Analysis and Synthesis, Fitter, Assembler, and Timing Analyzer with zero errors
and 301 warnings. It uses 16,128 ALMs, 25,288 registers, and 119 RAM blocks.
All reported setup and hold slacks are positive, with +0.017 ns the tightest
overall result. This is not timing signoff: the report still contains
unconstrained generated PCIe transceiver clocks and ignored fitter assignments.
The exact SOF hash, `436c11460a56b0057df89dea3c87c7eddcdec3d256fe5fd0ff069414609cdb05`,
is recorded in [STATUS](../VALIDATION.md); reports are in the ignored
`build/catapult-diag.oWlkLs/project/` directory.

**CONFIRMED on this card:** the SOF was loaded through JTAG to FPGA SRAM only.
Within 64 seconds of the completed programming operation, a bounded ABI 0.3
BAR0 snapshot reported `READY`, application memory enabled, 1,048,574 usable
4-KiB pages, and 2 retired pages (all 1,048,576 pages accounted for). The DDR
capability is ready and degraded. PCIe1 remained Gen1 x1, PCI command was
restored to `0x0000`, the Adaptec volume stayed mounted, and the SSH route
stayed on `eth0`. The binary/JSON snapshot and hashes are in [STATUS](../VALIDATION.md).
This establishes one successful full-span startup qualification and DBE/data-mismatch
page retirement result on this card. It does not establish that the same two pages
are repeatable physical defects, startup SBE address/count capture, ECC
behavior after startup, runtime retirement, sustained application traffic,
scrub, repair, or data recovery. The later one-page allocated-client smoke path
is recorded above.

The preceding integrated image had remained in `QUALIFY` with zero published
pages. **INFERRED:** the earlier wrapper paused on the EMIF's sticky ECC
interrupt, while having no path to issue the historical host-side EMIF CSR
clear. The corrected image's completion with the interrupt left uncleared is
consistent with that diagnosis, but the old image did not expose an internal
pause/progress trace, so the exact stall point was not measured.

## Required behavior

Every card builds its own fault map at startup. Do not assume all ten available
cards share U54's condition or any other card's bad-page list. After DDR
calibration, the FPGA keeps the application memory interface unavailable until
the selected startup test has finished. A failure in one physical page must not
silently become application data.

Use 4 KiB as the initial retirement unit. A 4-GiB address space has 1,048,576
such pages, so a one-bit bad-page bitmap needs 1,048,576 bits (128 KiB). The
address conversion for the current 512-bit BIST is `page = word_address[25:6]`;
confirm the final system's address units at the wrapper boundary. A standalone
Quartus fit confirms that the map alone uses 64 M20K blocks (3% of the fitted
device); the integrated platform fit must still verify timing and resource
contention. Keep metadata outside user DDR until the memory test has completed.

Startup qualification should collect, at minimum, page address, March phase,
expected/observed bit mask, ECC classification and test version. Any
uncorrectable error immediately marks its page bad. Corrected single-bit errors
are counted and scrubbed where the controller returns corrected data; repeated
corrections on a page make it suspect and trigger a retest or retirement policy.
Do not label an isolated corrected error a permanent defect without repeat
evidence. The startup result includes tested bytes, bad pages, corrected and
uncorrectable counts, test duration, memory clock and calibration result.

At runtime, every memory client must pass through the card's health-managed
interface. The service records corrected-error events and performs a
read-correct-write scrub when safe. An uncorrectable error poisons and retires
the containing page, blocks new requests to it, drains or fails outstanding
transactions, and reports the exact page and syndrome. Existing data from an
uncorrectable page cannot be transparently reconstructed without redundancy.
The demonstration application therefore needs a recoverable workload (for
example, checksummed data with a second copy or a checkpoint) to show recovery
rather than merely showing error containment.

The application-facing API should allocate healthy physical pages and return
handles; user logic should not invent physical DDR addresses or bypass the
health gate. On runtime retirement, the manager can allocate a spare page and
remap a logical handle only when it has a verified copy of that page's data.
Otherwise it reports data loss to the application, which can restore from its
replica or checkpoint. This boundary is necessary to avoid promising universal
transparent recovery.

## Card-resident blocks and host interface

The intended data path is:

```text
DDR clients -> health gate / page allocator -> ECC-capable DDR controller
                    |                 |
             bad-page map       ECC monitor + scrubber
                    |                 |
             event/result log <- service control/status
                                      |
                                  PCIe BAR
```

The PCIe BAR is for configuration, health status, event records and test
control; it is not the authority for detecting faults. The FPGA owns the test,
map, ECC response and traffic gate, so the card can make its memory safe before
the host or application relies on it. Existing PCIe and DDR bring-up images are
separate today; combining them is an explicit integration milestone.

The initial register interface should report version/capabilities, memory
size/clock, calibration state, health state, test progress, usable/bad-page
counts, ECC counters, last error, and a bounded event-log read port. Commands
should start a destructive test only when the application is stopped, request a
page retest, and acknowledge/read event records. Register addresses and bit
definitions become stable only after the integrated endpoint is built and
tested; this document does not reserve BAR offsets.

## Build and verification sequence

1. **Close the diagnostic loop.** Fix timing in a targeted test image and
   retest the three observed words with several data backgrounds. Keep the
   full-capacity logs as the baseline. Establish whether errors remain at the
   same pages and whether BIST and ECC classifications agree.
2. **Implement and simulate the page map.** Test page-address conversion,
   duplicate fault reports, concurrent lookup/retirement, reset clearing,
   counters, and allocator exclusion. Add a synthesized resource estimate.
3. **Make the card run startup qualification.** Move BIST start, progress,
   failure recording and page marking into the card. The host may read status,
   but must not be required to pause the test or associate each interrupt with
   an address.
4. **Integrate the PCIe endpoint.** Expose the health service through a
   documented BAR interface while preserving the proven lane-0 behavior and
   existing storage/SSH host stability.
5. **Add a protected demo workload.** Route all application accesses through
   allocation handles, prove bad pages are never handed out, then demonstrate
   runtime correction, scrub, retirement and recovery from a replica or
   checkpoint.
6. **Validate across cards.** Run each card's own startup qualification, save
   its map and result with a board identifier, compare fault patterns, and
   distinguish measured card-specific faults from community routing claims.

`make check`, `make test` and ordinary builds must remain non-programming. Live
DDR tests are destructive to volatile card DDR and belong in clearly named
hardware-integration commands. A `.sof` is loaded only after fit, assembly and
timing review; no flash or EEPROM write is part of this exploration.

## Known limits and open decisions

- The current evidence establishes repeatable ECC/mismatch events, not failed
  DRAM silicon. Chip U54 is a community-supported route inference.
- A complete startup scan may take too long for every application. Measure the
  current full test time on-card, then provide a fast screen and a full
  qualification mode with clearly different coverage claims.
- The runtime controller must capture every ECC event before status registers
  overwrite or coalesce it. Determine whether the generated EMIF supplies an
  event FIFO or only counters and last-error state.
- The standalone bitmap fits in on-chip RAM at 64 M20Ks (3% of available M20Ks).
  The integrated platform must still account for that memory alongside DDR,
  PCIe and application logic and verify timing/resource margin. If future
  growth makes the map too large, reserve protected metadata only after startup
  qualification and protect it with checksums and redundancy.
- Transparent page remapping needs a logical-to-physical allocation layer and a
  trustworthy copy. On an uncorrectable error, application-level redundancy is
  required to preserve the contents.
- Retire-page granularity and thresholds for corrected errors are policy
  choices to validate against actual error behavior, not assumptions about a
  permanent bad-cell map.
