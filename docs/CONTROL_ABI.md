# Whole-card control and host ABI — draft

Status: **product integration draft, not a compatibility promise**. ABI 0.7
has one physical host → allocated healthy DDR page → host connectivity pass;
see [STATUS](../VALIDATION.md) for image identity and evidence limits. Its allocator-
owned DDR target is reached through the stock DMA masters, not a CPU payload
BAR. Optional experimental ABI 0.8 adds reset-held QSFP raw diagnostic capture
with measured logical captures while all resets remain asserted. Experimental
ABI 0.9 integrates raw-PMA lane qualification in source/build work, with no
physical native-link validation yet. It advertises an 8-KiB control address
space, interface-0.3 QSFP records at `0x1000/0x1500`, and a separate bounded
native service; see [native register contract](QSFP_NATIVE_ABI.md).
Optional source integration ABI 0.10 adds a read-only on-die temperature
peripheral at `0x2000` (64 bytes), preserving the selected QSFP interface and
a 16-KiB aperture. It is not hardware-qualified; see the
[temperature contract](TEMPERATURE_ABI.md).
Final IDs, queue layout and production compatibility remain unfrozen.
The new read-only [DMA transport profile](DMA_TRANSPORT_PROFILE.md) uses PCIe
capability interface0.2 and reserved header words0x2c–0x3c; it preserves the
global ABI and other capability layouts. Combined-image hardware qualification
is pending. See STATUS for newer measured QSFP/temperature results; the early
proposal sections below are historical design context.
The legacy diagnostic snapshot is a separate interface; see
[COMPOSITE_DIAGNOSTIC](COMPOSITE_DIAGNOSTIC.md). This draft defines the shared
behavior for FPGA logic, the Linux driver and userspace tools.

## Goals and boundaries

- One active PCIe1 function provides standard PCI enumeration, a versioned
  control/status ABI, event delivery, and bounded DMA queues. PCIe2 remains
  absent by design.
- The driver discovers features rather than assuming every subsystem exists
  in every image. Each capability reports its instance, interface version,
  flags, register-window offset/size, and validity.
- Slow health/status data uses MMIO registers. Bulk application data uses DMA
  buffers mapped by Linux DMA APIs; the FPGA never receives host physical
  addresses from userspace.
- An unhealthy subsystem reports a typed degraded state. It only blocks its
  own capability unless the platform supervisor classifies the fault as
  platform-wide. The PCIe diagnostics path remains available when its clock is
  working.
- Register layout, access width, reset value, side effects, and ownership are
  specified for every field before it becomes writable. Unknown board pins and
  unverified EEPROM/flash are not made active by this ABI.

## Discovery model

The final Qsys/HIP build must provide one designated control BAR with a
read-only, naturally aligned 32-bit little-endian discovery header at offset
zero. **The BAR number, size, and all product offsets remain undecided.** The
product header is distinct from the diagnostic image's BAR2 `CAPI` ABI v2.

The generated PCIe1 inventory/composite source currently maps HIP CRA at BAR2
offset `0x0000`, the stock DMA control window at `0x4000`, and diagnostic
snapshot PIOs at `0x6000` through `0x6070`. The fitted prototype exposed BAR0 as
a 16-byte window and BAR2 as 32 KiB. This makes BAR2 a useful candidate for
product control, but its current offset zero is occupied; BAR0 would need a
larger mapped window for the proposed header and directory. Reconcile this
map before assigning product offsets or changing the prototype ABI.

The first product header is proposed to contain:

| Field | Meaning |
| --- | --- |
| Magic | Stable four-byte platform identifier; not a PCI vendor/device ID substitute |
| ABI major/minor | Breaking and additive interface revisions |
| Header length | Bytes the current header version defines |
| Directory offset/count | Location and number of capability records |
| Global-status offset | Read-only platform and startup state |
| Event-window offset/size | Event queue registers and event records |
| Image/build identifier | Reproducible design identity for logs and support |

Each directory record identifies a capability type and instance, interface
version, flags (present, ready, degraded, interrupt-capable), and a bounded
register window within the control BAR. Reserved fields read as zero. Software
checks the magic, major version, header bounds, directory bounds, capability
count, and every window before accessing subsystem state. Unknown capability
types and newer minor versions are skipped using their declared lengths.

### Proposed BAR allocation

The working recommendation is a 4-KiB, 32-bit, non-prefetchable BAR0 for the
product control ABI. It replaces the current 16-byte prototype PIO with a
read/write register window whose fields are individually defined as read-only
or command/acknowledgment registers. A 4-KiB footprint is small enough for
multiple-card host resource allocation and can hold discovery, a bounded
capability directory, global/per-capability snapshots, and a compact event
ring. This remains a **proposal** until the generated HIP BAR sizing, Linux
resource allocation, and event access semantics are built and reviewed.

Keep BAR2's prototype mappings out of the product ABI until the command and DMA
queue design is settled. The current map uses BAR2 offset `0x0000` for HIP CRA,
`0x4000` for test DMA control, and `0x6000`–`0x6070` for diagnostic snapshot v2.
The implementation may preserve the diagnostic window for service tooling or
replace it under an explicit ABI version change. Do not put the product header
at BAR2 offset zero without first moving or reserving the existing CRA window.

Under this proposal, BAR0 is partitioned as follows; these offsets are design
targets, not yet RTL assignments:

| BAR0 range | Proposed use |
| --- | --- |
| `0x000`–`0x0ff` | ABI header and build identity |
| `0x100`–`0x2ff` | Up to 32 capability directory records, 16 bytes each |
| `0x300`–`0x3ff` | Global status and event producer/consumer/overflow registers |
| `0x400`–`0xfff` | Up to 96 fixed 16-byte event records, with explicit valid/sequence semantics |

Subsystem registers beyond the directory live in declared windows. Bulk data
never uses a prefetchable BAR mapping of DDR; applications move it through the
DMA API.

The capability set must be able to describe at least PCIe endpoint health,
DDR/ECC health, QSFP0, QSFP1, board telemetry, clocks/reset, application
settings, GPIO/LEDs, and the event service. An absent or unverified physical
subsystem is reported absent/invalid; it is not represented by a fabricated
zero reading.

## Health and events

The global status reports boot phase, `control_plane_ready`, application
readiness, degraded state, platform fatal state, and a stable failure code. The
startup policy is implemented in the isolated `platform_supervisor` RTL and
documented in [APPLICATION_PLATFORM](APPLICATION_PLATFORM.md#runtime-guarantees);
integration and board validation remain open.

Events are records with a monotonically increasing sequence number, event type,
capability/instance, severity, timestamp or clock-domain identifier, and
event-specific payload. The service must distinguish at least startup
transitions, capability ready/degraded/fault/recovery, DDR corrected and
uncorrectable errors, bad-page retirement, QSFP link/BER transitions, telemetry
thresholds, settings validation failures, DMA errors, and host reset/removal.
Overflow is explicit and counted; the consumer can detect a gap and recover
current state from capability registers. Delivery may begin with polling. The
experimental ABI 0.3 Gen1 image routes the event queue's pending level to the
PCIe HIP interrupt input and has been loaded and BAR0-validated on this card.
The generated HIP emits MSI message 0 and gates source bit 1 through a
reset-disabled mask at BAR2+0x50. The lab driver enables that bit, verifies DMA
idle, then enables BME and registers vector 0. Three consecutive test events
each delivered one MSI; polling remains available as a watchdog fallback.

## DMA and host-driver contract

The eventual driver follows normal PCI resource ownership and DMA mapping
rules: enable and claim the function, negotiate an explicit DMA mask, map pages
through the Linux DMA API, keep descriptor and payload bounds checked, and stop
or drain the engine before reset, unbind, suspend, or removal. The FPGA consumes
only addresses and lengths from validated, driver-owned descriptors; alignment,
maximum length, outstanding-request limits, completion ordering, and timeout
behavior are explicit ABI fields or constants.

No DMA queue or interrupt layout is frozen in this draft. The measured test
engine currently has a 1-MiB translated address window and a 1,016-byte maximum
single request; those are diagnostic implementation limits, not acceptable
product ABI limits. The generated HIP advertises four messages in PCI
configuration space but fixes `MsiNum_o` to message 0 in this integration; the
Qsys receiver index is a separate HIP status bit. MSI-X is disabled. The driver
sets the HIP source-enable bit at BAR2+0x50, checks that DMA is idle, and enables
BME before relying on MSI. Keep polling as a watchdog fallback.

PCI configuration space remains the HIP's standard PCIe contract. The final
function needs a truthful, stable identity/class, sized BARs, correct reset
behavior, and clean Linux bind/unbind. Do not reuse the prototype test identity
as a product identity without choosing and documenting its ownership.

## Compatibility and safety rules

- Add fields within a declared header/capability record length for additive
  minor revisions. A major revision is required for changed meanings, access
  semantics, units, or incompatible layouts.
- Read-only state must not acknowledge, clear, start, or otherwise mutate a
  device operation as an incidental effect of reading it.
- Every writable command has an explicit safe-state value, privilege/ownership
  rule, busy behavior, timeout, error result, and reset interaction.
- Cold boot qualifies DDR automatically before application ownership, reporting
  coverage and duration before exposing memory. Destructive initialization is
  permitted only while all clients are gated and no application owns the data.
  Driver rebind or PCIe reset must not silently destroy a retained DDR session;
  explicit session invalidation and lifecycle reporting precede any retest.
  The allocator sees only qualified, non-retired pages.
- Settings storage remains unavailable until the physical device, ownership,
  endurance, and recovery path are confirmed and the write behavior is reviewed.
- Ordinary checks and Quartus builds never access the card. Volatile loading
  and live host tests stay separate, identified operations.

## Acceptance path

### Initial experimental control-window layout (0.1, retained for capture decoding)

This increment assigns local byte offsets within a 4-KiB window for simulation
and host decoding. It does not assign a physical PCIe BAR or claim HIP routing.
RTL uses a 32-bit Avalon-style read port: 12-bit **byte** address, aligned reads,
and variable-latency responses indicated by `readdatavalid`. The current
implementation guarantees a two-control-clock minimum response latency and
accepts back-to-back reads at one per clock. Most reads have no wait states;
the indexed page-map query at `0x330` and the allocation-rejection counter at
`0x35c` can assert `waitrequest` while their bounded services settle. Reads do
not have incidental side effects. Unsupported and unaligned addresses return
zero. Inputs are synchronous to the control clock.
Active-low reset cancels pending responses, clears the response pipeline, and
returns the supervisor to `WAIT_CLOCK`. Discovery reads resume after reset
release; subsystem status remains owned by the supplying managers.

| Offset | Field |
| --- | --- |
| `0x000` | `0x50544143` (little-endian bytes `CATP`) |
| `0x004` | ABI major in bits 31:16, minor in 15:0: experimental 0.1 |
| `0x008` | Header length, 64 bytes |
| `0x00c` | Window length, 4096 bytes |
| `0x010` | Directory offset, `0x100` |
| `0x014` | Directory count, 9 |
| `0x018` | Directory stride, 16 bytes |
| `0x01c` | Global status offset, `0x300` |
| `0x020` | Image identifier (build-supplied; zero means unspecified) |
| `0x024`, `0x028` | Event offset and length: zero until implemented |
| `0x300` | State bits 2:0; failure 7:4; control-ready 8; app-ready 9; memory-enabled 10; degraded 11; thermal-inhibit 12; latched platform-failed 13 |
| `0x304`, `0x308` | Usable and bad 4-KiB page counts (21-bit values) |

Directory record words are: type (16 bits), instance (16 bits); interface
version; flags; register offset (16 bits), register length (16 bits). Types
1–9 represent PCIe1, DDR, QSFP0, QSFP1, telemetry, clocks/reset, settings,
GPIO/LEDs, and events. All have interface version 0.1. Flags bits 0–3 mean
present, valid, ready, degraded. Invalid/absent entries suppress ready and
degraded flags. Each record currently has a zero-sized subsystem window:
discovery is implemented before subsystem command interfaces. Type denotes
the logical service, not evidence that a physical device has been measured.
Integration must supply truthful flags; defaults are absent/invalid.

Global health comes from `platform_supervisor`, preserving control during
DDR failures, gating memory on valid page qualification, and latching platform
failure until reset. Counts and capability flags are live samples, not an
atomic multi-register snapshot; software must treat them as diagnostics rather
than allocation authority. The card-resident memory manager owns allocation.

`scripts/read-platform-control.py` decodes a captured window without touching
hardware, validates header/directory/window bounds, and skips unknown types.
For event records it preserves the raw words and adds decoded metadata for the
known platform health and DDR retirement events; a nonzero reserved payload is
reported without inventing a valid page index.
Subsystem windows must not overlap discovery metadata, global status, or each
other; zero-sized windows must have offset zero.
This is tooling for ABI development, not a Linux driver or a live BAR reader.

### Experimental 0.2: bounded health events

Version 0.2 retains the discovery/status fields above and adds an eight-record
queue. The header ABI at `0x004` becomes 2; event offset/length at `0x024/0x028`
become `0x400/16`. Capability type 9 is now implemented: interface 0.2,
present/valid/ready flags, degraded after overflow, with its declared window
at `0x400` of length 16. Other capability versions remain 0.1.

| Offset | Access | Meaning |
| --- | --- | --- |
| `0x30c` | RO | Queued record count, 0–8 |
| `0x310` | RO | Dropped-newest count, saturating at `0xffffffff` |
| `0x314` | WO; reads zero | Acknowledge the head sequence using one full 32-bit write |
| `0x318` | RO | Rejected acknowledgment count, saturating |
| `0x31c` | RO | Next attempted sequence, wrapping modulo 2^32 |
| `0x400`–`0x40c` | RO | Head sequence, control-clock timestamp ticks, metadata, payload |

Empty head registers read zero; the count distinguishes an empty queue from
sequence zero. Producers never replace a queued head. Reads have no side
effects. A write pops only if the queue is nonempty and its head sequence
matches; stale or empty acknowledgments are rejected and counted. Partial or
unaligned writes and writes to other addresses have no effect. Simultaneous
pop and ingress can accept a new event even at full capacity. When full without
a valid pop, drop the newest attempt and advance the attempted sequence, so
the host can detect a gap as well as the overflow counter.

The current producer logs changes in the 32-bit global health word, including
an initial post-reset observation. Metadata bytes low to high are event type
1 (health snapshot), source 0 (platform), severity 0 (information), 1 (degraded)
or 2 (latched platform failure), and reserved zero. Payload is the health word.
Timestamp is a wrapping counter in the control-clock domain; no wall-clock
conversion is claimed. The current DDR runtime-retirement producer uses event
type 2, source 2 (DDR), severity 1 (degraded), reserved zero; payload bits
`[19:0]` contain the retired 4-KiB page index and `[31:20]` are zero. This
encoding is implemented and simulation-tested, but remains experimental until
the event type/source registry is frozen in a later ABI revision. The
`event_pending` status and `event_irq` output are the same queue-nonempty level.
Qsys routes `event_irq` through the PCIe HIP
interrupt input in the loaded Gen1 image. A live test measured HIP status bit 1
asserted while the event was pending and the source-enable register at
BAR2+0x50 was zero. With only mask bit 1 set and BME enabled after a DMA-idle
check, the event arrived on MSI message/vector 0, matching generated
`MsiNum_o=0`. The lab driver now performs this setup and restores the original
mask and BME state on unbind. The DDR runtime-retirement manager is integrated
through an asynchronous mailbox. Its event path is covered by
`tests/platform_runtime_retirement_event_tb.sv`; live runtime DBE delivery has
not yet been observed on the card.

### Experimental 0.3: bounded event self-test

Version 0.3 retains the 0.2 discovery, health and queue layout and adds a
one-shot diagnostic event command. This is an explicit, non-destructive way to
test the card-to-host interrupt path after the driver has enabled MSI. It does
not touch DDR, DMA, board-management pins, or persistent storage.

| Offset | Access | Meaning |
| --- | --- | --- |
| `0x320` | WO; reads zero | Write exactly `0x54534554` (`TEST`) with all four byte enables while the event queue is empty. Other values, partial writes, and requests while busy are ignored. |
| `0x324` | RO | Number of accepted self-test requests, modulo 2^32. |

An accepted request queues one record with event type `0xfe`, source 0,
informational severity, and payload `0x45565454` (`EVTT`). It is accepted only
when the queue is empty and no earlier test request is pending. The accepted
counter increments when the request is accepted; the event follows through the
same queue, pending-level interrupt, MSI and driver drain path as health events.
The host command is exposed through the lab driver's root-only `event_test`
sysfs attribute, which validates the key and empty-queue condition. This is a
diagnostic command, not an application data path.

The loaded Gen1 image accepted the command on this card, and the resulting
record produced an MSI after the HIP source mask and BME were configured. A
Quartus build alone does not establish this behavior; keep the hardware test
separate from ordinary host-only validation.

One driver-owned consumer must serialize the complete read/ack sequence:
read count, read the four head words, then write its sequence to `0x314`.
Limit a drain batch to eight records and return control to the caller.
Reset empties the queue and resets its sequence/timestamp/counters. The future
driver must stop/drain MMIO around reset and reinitialize its cursor afterward;
tokens must never be reused across reset. The capture decoder displays head,
loss and rejection counters but does not acknowledge hardware.
Its `drain_events` helper accepts driver-owned ordered 32-bit read/write
callbacks, limits each polling batch to eight records, verifies stable head
sequence, and checks acknowledgment results. Host tests cover sustained ingress,
sequence gaps, torn records and rejected tokens. A separate lab-only Linux
module at `host/linux/catapult-control/` validates this exact prototype identity
and ABI 0.3. The current lab driver serializes bounded event acknowledgment, retains the
latest eight records in a pollable read-only sysfs log, requests MSI message 0,
enables HIP source bit 1, and runs a 250-ms polling watchdog. Before enabling
BME it verifies the DMA block is idle; unbind restores the original HIP mask
and clears BME. Three consecutive ABI 0.3 self-test events each delivered one
MSI and drained without new loss. The diagnostic driver still has no DMA,
reset, or recovery interface and is not a product driver. The capture helper remains a
decoder, not hardware transport; production reset exclusion and event-consumer
ownership remain open.

**Current image check,2026-10-23:** one self-test on ABI 0.7 delivered one
vector-0 MSI and drained sequence 5 through the Linux control driver. This
confirms the same event path on the current image; it does not qualify DMA
completion interrupts or production reset/recovery. See the
[driver recovery record](ENGINEERING_2026-10-23_KERNEL_DRIVER_BIND.md).

### Experimental 0.4: indexed DDR bad-page map query

Version 0.4 retains the 0.3 header, capability, event and status layout, then
adds a read-only page-bit query for the card-resident DDR bad-page bitmap. It
avoids copying the 128-KiB bitmap into a small BAR or adding a second RAM port.
The query arbitrates round-robin with allocator scanning and application
health lookups on the map's existing synchronous M20K read port; retirement
keeps the map's existing priority. Queries therefore have variable latency and
must honor Avalon `waitrequest`.

| Offset | Access | Meaning |
| --- | --- | --- |
| `0x32c` | RW, selected page | Write a 20-bit 4-KiB page index in bits 19:0; upper bits are ignored. Reads return the selected index. Selecting a page does not change the bitmap. |
| `0x330` | RO, query result | Reading with `page_map_ready=1` queries the selected page and stalls until the synchronized DDR-domain response arrives or 125,000 control-clock cycles elapse (0.5 ms on the PCIe core clock at 250 MHz; 1 ms when a build runs the control plane on the 125-MHz board clock, `CATAPULT_CONTROL_CLOCK_SPLIT=1`). Bit 0 is one for a retired/bad page; bit 1 marks a timeout and makes bit 0 invalid; bits 31:2 are zero. If the page map is not ready, the read completes with zero; software must check global readiness before interpreting it. |

The request and result cross between PCIe and DDR clocks through a single
outstanding toggle mailbox. Reset on either side cancels an in-flight query;
it never changes DDR contents. The page map only adds bad pages during a live
session, so a full host scan can bracket its 1,048,576 indexed reads with
`0x308` bad-page counts. If the count changes, discard the bitmap and scan
again. This is a consistency check, not a persistent snapshot or a guarantee
across reset.

`make sim-platform-runtime-retirement-event` now includes a real DDR/PCIe
clock-domain query after a simulated client DBE: the retired page reads bad,
and a healthy page reads good, in Icarus and Verilator. The separate control
simulation checks the Avalon wait, indexed register behavior, byte enables,
and bounded timeout. A timed-out read returns bit 1 rather than holding the
host read indefinitely, and the host sweep aborts at that page. **CONFIRMED on
this card:** the ABI 0.4 whole-card image, including the bounded query timeout
and reviewed CDC constraints, was built and loaded to FPGA SRAM. After a
PCIe1-only remove/rescan corrected stale BAR config following reconfiguration,
the guarded BAR0 reader reached `READY`; page 0 returned good without timeout.
The host utility scanned all 1,048,576 page entries twice. Each scan's
card-wide bad-page count remained two and matched the two set bits; the
bitmaps matched byte-for-byte. The measured indices for this configuration
session were `0x7be1e` and `0x7c13e`. This is a live result for one session,
not proof of stable page identity across resets or live runtime-retirement
behavior. The host-side utility
`scripts/read-platform-bad-page-map.py` exports an LSB-first packed bitmap,
brackets the scan with the card-wide bad-page count, verifies full-map count
agreement, and refuses to write output when the map changes during the scan.
The utility requires an unbound endpoint and BME off;
it temporarily enables only memory decode and restores the exact PCI command
and selected-page register.

`hardware/platform/ip/catapult_platform_control_hw.tcl` describes the 4-KiB Avalon
component. `make platform-build` generates a separate PCIe1 target with BAR0
connected to that component and BAR2 diagnostic mappings retained. Its current
capability set is PCIe1, clocks/reset, and events; DDR and other services are
reported absent/unqualified and startup remains waiting for DDR. The target
passed generation, fit, timing review and live x1 BAR0 reads on this card; see
[PLATFORM_INTEGRATION](PLATFORM_INTEGRATION.md). The original inventory and
composite targets remain source-compatible. `make platform-build` only builds
and never loads hardware.

After PCIe enumeration and resource assignment,
`python3 scripts/read-platform-pcie.py BDF --output CAPTURE` reads BAR0 and
decodes it. This hardware integration command requires the prototype identity,
4-KiB non-prefetchable BAR, enabled memory decode, disabled bus mastering, and
no bound driver. It verifies configuration against the Linux BAR assignment
and the CATP ABI, then maps `resource0` read-only. Live reads passed on the
development card; the command performs no configuration repair, event
acknowledgment, or DMA. It is not a Linux driver. Ordinary checks never invoke
live capture.

1. Review this logical ABI against the existing diagnostic v2 snapshot, HIP
   Qsys map, PCIe DMA test path, and Linux driver requirements; assign BARs and
   offsets only after the hardware map and supported transaction widths are
   established.
2. Add a machine-readable ABI definition and generate or validate matching RTL
   constants and Linux header definitions from one source of truth.
3. Simulate discovery bounds, unknown capability skipping, read-only semantics,
   event sequence/overflow, reset recovery, and invalid DMA descriptors.
4. Build the integrated Quartus target and inspect fit, timing, pin, and
   unconstrained-path reports.
5. In separately reviewed hardware tests, verify enumeration/configuration,
   BAR sizing, driver binding, polling, interrupts, DMA integrity, timeouts,
   reset, unbind, and hot-removal/reboot recovery. Record each result with the
   evidence labels in `AGENTS.md`.

### Experimental 0.5: fail-closed DDR DMA page window

Version 0.5 retains the ABI 0.4 map query and adds a selector for one 4-KiB
logical DDR page. The optional PCIe DMA target is assigned DMA-system address
`0x00200000`; its local byte offset `[11:0]` is combined with the selected page
to form `{page, offset}` for the existing DDR ownership lookup and access
guard. Page selection does not give the host direct DDR addressing and does
not bypass allocator ownership or bad-page rejection.

| Offset | Access | Meaning |
| --- | --- | --- |
| `0x334` | RW, window selector | Read bits `[19:0]` as the selected page and bit 20 as active/valid. A write is accepted only with all four byte enables, bits `[31:20]` zero, application memory ready, and the target idle. Reset leaves the window invalid. |
| `0x338` | RO, window status | Bit 0 is active/valid; bit 1 is a sticky rejected-configuration error; bit 2 reports an Avalon command or response in flight. Bits `[31:3]` are zero. A valid selector write clears the sticky configuration error. |

Active validity is combinationally gated by `memory_access_enable`; loss of DDR
readiness closes the window immediately without discarding the selected page.
An invalid-window read returns zero and sets target operation error 8 without
issuing a DDR request. An invalid-window write is discarded and reports the
same sticky target error because the Avalon-MM target has no write-response
error channel. The target error register is not yet routed to BAR0 or an event.
Ownership rejection completes a failed read with zero and the adapter's typed
error; clients must consult operation-error status before treating zero as
valid data.

The target accepts one 64-bit beat at a time and Qsys inserts a burst adapter.
The selector is locked while an Avalon beat is asserted or outstanding, but
that signal cannot prove the stock DMA engine is idle between beats. A host
driver must stop or drain both DMA directions before changing the selector and
must not let a transaction cross the 4-KiB aperture. This experimental
interface is not yet a production DMA queue or a complete full-memory mapping.
Icarus and Verilator tests cover selector mapping, fail-closed invalid reads,
owned-page write/read, unowned-page rejection, byte-lane placement, and
busy-window behavior. Qsys generation demonstrates target integration and
burst splitting only; no physical DMA or DDR transfer has been tested.

### Experimental 0.6: PCIe-to-DDR page allocation requests

ABI 0.6 adds a one-command-at-a-time BAR0 allocation API and connects it in the
composite to the AFI-domain result ledger and DDR allocator client 1. The
service-present bit and DDR capability minor version are compile-time
advertisements; a hardware load and readback are required before treating the
interface as available on a particular image.

| Offset | Access | Meaning |
| --- | --- | --- |
| `0x340` | RW, request ID | Full 32-bit host sequence. A full-word write arms the ID only when no allocation request/result is active. |
| `0x344` | WO, submit | Full-word `0x414c4c4f` (`ALLO`) submits the armed ID. Other or busy writes are rejected and counted. |
| `0x348` | RO, status | Bit 0 service present; bit 1 result page valid; bit 2 request pending in BAR control; bit 3 request in flight; bit 4 result valid. Bits 31:5 are zero. |
| `0x34c` | RO, result ID | Sequence associated with the retained result. |
| `0x350` | RO, result status | 0 granted, 1 exhausted, 2 stale ID, 3 not ready. |
| `0x354` | RO, result page | Granted 20-bit 4-KiB logical page; zero when no page is valid. |
| `0x358` | WO, acknowledge | Full-word write of the matching result ID consumes the result. Mismatched or partial writes are rejected. The ID is captured first and compared with the stable result in the following PCIe cycle; writes are backpressured while that acknowledgment drains. |
| `0x35c` | RO | Saturating count of rejected allocation ID, submit, and acknowledgment writes. Reads wait until the acknowledgment and rejection-count stages drain so the returned count includes the latest rejected command. |

Reads are side-effect-free. A rejected second submission does not replace the
in-flight command. The AFI ledger returns `NOT_READY` without consuming a page
when memory is not application-ready; it returns `EXHAUSTED` when no healthy
page remains. A monotonically increasing ID is required after the first
accepted allocation. Replaying the latest allocation ID returns its cached
page, while an older ID returns `STALE_ID`; neither retry consumes another
page. There is no deallocation or reuse operation.

The asynchronous PCIe/AFI mailbox holds payloads through the toggle handshake.
PCIe reset resets only the mailbox/control side; the AFI ledger remains active
and republishes a result after re-arm. The host must retry an uncertain command
with the same ID. Full FPGA reset resets both the allocator and ledger; ABI 0.6
does not yet expose a session-generation field, so a driver must discard all
page handles after a full device reset.

The production-capacity BAR→mailbox→ledger→allocator composition passes Icarus
and Verilator simulation, including `NOT_READY`, grant, idempotent retry,
stale-ID rejection, and PCIe reset before grant and before result acknowledgment.
The composite Qsys conduit is generated and compiled. The seed-4 image with the
staged acknowledgment path was loaded into FPGA SRAM and BAR0-validated on
2026-10-15. It reports positive setup and hold slack in all four timing corners
(+0.146 ns and +0.030 ns worst), but TimeQuest still reports incomplete
setup/hold coverage. The top constrained PCIe path is from HIP synchronized
data to `readdata[2]`.

**CONFIRMED on this card:** a host request returned healthy page 1 with status
`GRANTED`; the matching full-word acknowledgment drained the result, and a
same-ID retry returned cached page 1 without consuming another page. A
targeted indexed-map query confirmed page 1 was not marked bad. The C probe
`scripts/test-platform-allocation.c` uses aligned volatile 32-bit MMIO stores,
keeps BME off, and restores PCI memory decode. An earlier Python `mmap`
write attempt increased the rejected-command count by four; the exact write
behavior that caused those rejects remains **UNKNOWN**. The C same-ID replay
left that counter unchanged. One page remains allocated until FPGA reset.

This validates page allocation and acknowledgment only. The allocation API
grants pages. No physical PCIe-to-DDR data transfer is established. Keep bus
mastering off until the integrated candidate has been separately reviewed and
the host DMA descriptor path is ready.

### Experimental 0.7: allocator-owned PCIe-to-DDR beat path

The maintained target now advertises its actual presence in bit 3 of BAR0
`0x338`. This is the compile-time `DDR_DMA_SERVICE_PRESENT` parameter, set by
Qsys generation only when `PLATFORM_DDR_DMA_TARGET=1`. Bits 0/1/2 keep their
valid/config-error/busy meanings; bits 31:4 are reserved. A missing target
cannot open the selector even when DDR is healthy. Allocation support and ABI
version alone do not prove that this DMA address reaches DDR: the non-DDR
diagnostic topology contains on-chip RAM at the same card-local address.
Payload tools must require presence before accessing that target. Earlier
experimental 0.7 builds without the bit do not qualify for this test.

ABI 0.7 adds read-only DMA error status and an exact full-word clear command.
The optional build integrates the PCIe Avalon target, the asynchronous
PCIe-to-AFI mailbox, a 64-bit-to-512-bit DDR adapter, and allocator client 1.
The target window still selects one 4-KiB page. The AFI memory service is the
authority: every transaction passes its allocation-owner, bad-page, runtime
retirement, and ECC response checks. The adapter's identity lookup only maps
the selected logical page to the same physical page; it grants no access.

| Offset | Access | Meaning |
| --- | --- | --- |
| `0x360` | RO | Bit 4 is sticky DMA operation-error valid; bits `[3:0]` are the error code; bits `[31:5]` are zero. |
| `0x364` | WO | Clear the sticky target error by writing `0x434c4541` (`CLEA`) with all four byte enables. Other values and partial writes do nothing. |

There is no selector-disable command in this experimental ABI. A test starting
with an invalid window may leave its newly allocated page selected and must
report that volatile change. It cannot claim to restore the invalid state by
writing page zero; that would configure a valid page-zero selection. Full FPGA
reset invalidates the window and all page handles.

The Avalon target completes one beat at a time; Qsys splits stock DMA bursts
before the target. The host must drain both DMA directions before changing
the page selector and keep each operation within the selected 4-KiB aperture.
On Gen3 native-DMA images, the BAR0 window keeps this ABI. Writing it programs
slot 0 of the gate's aperture table (legacy mode). Multi-page transfers instead use the
BAR2 aperture registers (0x21c–0x230), documented in
[GEN3_DMA_HOST_TOOL.md](GEN3_DMA_HOST_TOOL.md) and
[MULTI_PAGE_DMA.md](MULTI_PAGE_DMA.md).
This is the first integrated data path, not yet a throughput design: DMA-API
buffer ownership, multiple outstanding requests, burst splitting correctness,
and host reset/error recovery still need verification. A Quartus fit or paired
simulation cannot establish physical card data movement. The separate
supervised lab harness has now established bounded physical owned-page
transfers and one live unallocated-page read rejection; those results do not
qualify a general-purpose driver or DMA service.

The `ddr_dma_owned_service_path_tb` regression composes the PCIe Avalon target,
clock-domain crossing, DMA adapter, allocator ownership service and modeled DDR
in both Icarus and Verilator. It checks a valid page read/write, cross-client
and unallocated-page rejection, then retires an allocated page and verifies a
subsequent read returns the retired-page error without issuing another DDR
command. This remains composed simulation evidence for cross-client and
runtime-retired rejection. A separate live 8-byte read from a healthy
unallocated page returned zero with ownership error 4, then an owned-page read
recovered; it does not validate live DBE injection or post-retirement behavior
on the physical card. See the [live rejection record](ENGINEERING_2026-10-17_DDR_UNOWNED_READ.md).

## Current decisions and unknowns

| Topic | State |
| --- | --- |
| One PCIe1 function; PCIe2 absent | User-selected design boundary |
| Diagnostic register snapshot | Existing ABI v2, eight read-only BAR2 words at `0x6000`–`0x6070` |
| Experimental platform BAR number and size | **CONFIRMED on this image/card:** 4-KiB non-prefetchable BAR0 allocated and read on Gen1 x1; final product identity/compatibility promise remains undecided |
| Product identity and class | Unknown; prototype identity is not selected for product use |
| DMA queues and address width | Product queues remain unimplemented; ABI 0.5 defines only an experimental single-page 4-KiB target aperture. The diagnostic host IOVA translator remains limited to 1 MiB. |
| Interrupt transport | MSI message 0 and HIP source-mask setup confirmed; recovery and sustained stress unverified |
| Capability directory and event schema | Experimental 0.2 discovery/status and bounded health-event queue; simulations and live x1 BAR0 reads pass. A native aligned 32-bit acknowledgment popped a record; Python `mmap` assignment caused extra rejected writes and must not be used for the command register. |
| Sensor/QSFP/settings fields | Names and units depend on confirmed hardware mapping and validity |

### Experimental 0.8: reset-held QSFP raw diagnostics

Only `CATAPULT_QSFP_DIAGNOSTICS=1` composite builds report ABI 0.8. The
ordinary PCIe/DDR build retains 0.7. Existing DDR and event registers retain
0.7 semantics. QSFP0/1 directory records use interface 0.2, 64-byte windows
at `0x500` and `0x540`, and present=1, valid=ready=degraded=0. These identify
the implemented logical PHY services; they do not identify physical cages,
module presence, lane mapping or a usable link. The diagnostic snapshot's
own valid bit is separate from capability validity. CSR applicability remains
unverified even after a capture completes.

The bounded DDR host workflow and C helper explicitly admit 0.7 and 0.8
under their existing DDR layout/readiness/ownership checks. ABI 0.8 support
does not issue QSFP commands or relax DMA mapping/recovery requirements.
Unknown ABI versions remain rejected; live acceptance is recorded per image.

For each window, offsets below are relative to its base. All fields reset to
zero except immutable status bits `[3:0]`, map revision and clock frequency.
Read-only fields have no PHY read side effects. Every command is a full-width,
aligned 32-bit write. There is one serialized consumer per logical port.

| Relative offset | Access | Meaning |
| --- | --- | --- |
| `0x00` | WO; reads zero | Write `0x534e4150` (`SNAP`) to explicitly consume one capture. Reject malformed/partial writes, a busy port, or a timed-out port. No PHY write command exists. |
| `0x04` | RO | Bit 0 service present; 1 all PHY resets held; 2 map applicability unverified; 3 capture consumes diagnostics; 4 busy; 5 complete snapshot valid; 6 timed out. Other bits zero. |
| `0x08` | RO | Capture acceptance sequence, incremented once per accepted command, wrapping modulo 2^32. |
| `0x0c` | RO | Rejected commands, wrapping modulo 2^32. |
| `0x10..0x20` | RO | Five raw words, candidate PCS offsets `0x013..0x017` in order. No link/BER interpretation promised. |
| `0x24` | RO | Candidate map revision 1; this is not proof of applicability. |
| `0x28` | RO | Status-clock design frequency 125,000,000 Hz, not a frequency measurement. |
| `0x2c..0x3c` | RO | Reserved zero. |

An accepted start clears the previous snapshot and validity. Completion publishes
the coherent five-word result through a toggle mailbox. Timeout publishes no
partial words, latches timeout, and fences this port until the PCIe/platform
reset resets the entire mailbox. Untagged late CSR responses cannot be safely
attributed to another capture. Reset during capture invalidates both mailbox
ends; the PHY CSR itself must also be reset/drained before any later capture
if a physical integration can retain responses across that reset. The current
optional image permanently asserts PCS RX, PCS TX and PMA resets and ties all
TX MII inputs to zero. It contains no software path to release these resets
or drive module sideband controls.

The host must exclude device reset and other capture writers, issue the command,
flush the posted write with an ordered status read, check sequence advanced
once, and wait for busy=0 plus valid or timeout. Read sequence/status before
and after the five shadow words to detect concurrent captures. No automatic
polling of PHY registers occurs. See [map/read effects](QSFP_STATUS_MAP.md):
several candidate reads clear diagnostic bits. This optional build is not
eligible for loading until its combined fit, all timing corners and routing
review have been completed separately.
