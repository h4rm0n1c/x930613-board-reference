# Bounded PCIe-to-DDR connectivity check

The original 64-bit profile exercises an 8–4096-byte payload (multiples of 8)
through an allocator-owned healthy DDR page, using blocks of at most 1016 bytes.
The explicit 128-bit profile is described below. Both use deterministic `ramp`, `checker`, or seeded `xorshift32` patterns. The first physical pass (internal record, not published)
on 2026-10-16 is **CONFIRMED**. It does not establish throughput, sustained
integrity, driver recovery or whole-card acceptance.
Ten additional live repeats (internal record, not published), spanning
8–4096 bytes and three patterns, passed on 2026-10-17 with automatic host-state
restoration. A three-page isolation trial (internal record, not published)
and the maximum eight-page isolation trial (internal record, not published)
passed with deferred full-page rereads and automatic host-state restoration. A
bounded 128-iteration sustained-integrity trial (internal record, not published)
also passed on one page with final-content reread and automatic host-state
restoration. A [live unallocated-page rejection and recovery check](ENGINEERING_2026-10-17_DDR_UNOWNED_READ.md)
also passed with zero returned data and sticky error 4. Image eligibility and
the next dependency are recorded in [STATUS](../VALIDATION.md).

## Generated DMA width must match the helper

The earlier physical passes used a 64-bit generated DMA. The Gen2 ABI 0.8
composite auto-derived a **128-bit DMA**, despite the old input width hints.
ABI 0.8 is not a width identifier. The old helper's doubleword mode stalls this
core; see the measured timeout and generated-IP reproduction (internal record, not published).

`make platform-ddr-roundtrip-tool` builds the original 8-byte profile.
`make platform-ddr-roundtrip-tool128` builds `build/pcie-ddr-roundtrip128` with
16-byte native accesses, quadword control bit 11, lengths 16–4096 in multiples
of 16, and maximum chunks of 2032 bytes. Pass that exact helper explicitly via
`--helper` to the Python runner only after reviewing its match to the image.
Do not use the default repeat Make target for the 128-bit image: it selects the
8-byte helper. Neither profile is automatically inferred from PCIe speed.
The [corrected physical trial](ENGINEERING_2026-10-18_GEN2_DDR_NATIVE128.md)
passed at Gen2 x1: initial round trip, eight-page isolation and 128 full-page
integrity iterations, with clean DMA/mapping lifetime for each workflow.

An optional integration simulation checks the actual generated 128-bit core:

```sh
SIM_JOBS=8 make platform-ddr-generated-dma-sim DMA_RTL=/absolute/path/to/pcie_x1_dma_0.v
```

This runs Icarus and Verilator without hardware or IP generation. Ordinary
`make check` tests both C profiles against fake MMIO and does not require vendor
sources. The generated-IP trial checks burst accounting and completion, not
full PCIe/EMIF behavior.

## Offline commands

```sh
make platform-ddr-roundtrip-plan
make platform-ddr-roundtrip-tool
make platform-ddr-repeat-plan
python3 tests/test-pcie-ddr-harness.py
python3 tests/test-pcie-ddr-workflow.py
```

The default Python wrapper and compiled helper print a plan without opening
sysfs, config space, BARs or VFIO. `make check` compiles the helper and exercises
its admission, readiness, cancellation and mapping-release decisions offline.
The test build also exercises the production transfer routine with fake MMIO,
including disarming the previous GO before reloading LENGTH and cancellation
before the next GO. Its page-aware DDR model executes the production multi-page
write/roundtrip/deferred-reread function and checks three distinct physical-page
slots plus the full host guard. This is not a full emulation of VFIO or cleanup
failures.

## Required live state

The default 4-KiB profile admits experimental ABI **0.7 or 0.8**. ABI 0.8 adds the
reset-held QSFP diagnostic windows while preserving DDR/event semantics.
The C helper still checks the exact header/directory layout, DDR interface
0.2 and readiness before allocation or bus mastering. Unknown minor/major
versions, changed layouts and failed DDR services are rejected offline.
DDR transfers never issue QSFP snapshot commands. Compatibility tests do not
establish a physical payload pass on an ABI 0.8 image.

The explicit combined profile uses **ABI0.11**, a16-KiB BAR0 and the native128
helper built by `make platform-ddr-combined-tool128`. Both wrapper and workflow
require `--control-bytes 16384`; they verify the interface0.2 transport header
and reject an active/pending packet session before binding or publishing DMA
addresses. This profile's live acceptance is still pending; see
[transport/drain contract](DMA_TRANSPORT_PROFILE.md) and [STATUS](../VALIDATION.md).

The preferred outer runner, `scripts/run-pcie-ddr-workflow.py`, owns the
reviewed endpoint's runtime-PM/binding lifetime. It starts with the endpoint
unbound and memory decode/bus mastering off; it wakes the sole-child root port
before responsive config access, captures fresh ABI 0.7/0.8 state, checks the
expected acknowledged result ID, then binds only that endpoint to VFIO.
Default invocation and `--plan` do not access hardware.

An explicitly opted-in repeat run looks like:

```sh
make platform-ddr-repeat-check \
  ARGS="--allow-ddr-roundtrip --previous-result-id VERIFIED_ID --repeat 2 --length 4096 --pattern xorshift32 --seed 0x12345678 --log-dir UNIQUE_LOG_DIRECTORY"
```

The previous result ID must be checked for this boot, and the log directory
must be unique to this run. Repeat count is 1–8; every child consumes one new
allocator page and advances the ID once. The child must exit zero with an
explicit cleanup marker before another starts. After proven normal completion,
the runner repairs BAR/command changes caused by VFIO closing, unbinds,
restores the exact saved BARs/command/driver override and root power policy.
It never writes literal `(null)` as an override. A nonzero/signaled/missing-
marker or still-running child causes VFIO ownership and root wakefulness to
be retained. Cancellation forwards to and waits for the supervised helper;
there is no kill watchdog or automatic FPGA reset/rescan/programming.

For a single-session page-isolation trial, use `--page-isolation-pages 2..8`
instead of `--repeat > 1`:

```sh
make platform-ddr-repeat-check \
  ARGS="--allow-ddr-roundtrip --previous-result-id VERIFIED_ID --page-isolation-pages 3 --length 4096 --pattern xorshift32 --seed 0x12345678 --log-dir UNIQUE_LOG_DIRECTORY"
```

The helper consumes the next three allocator IDs in one VFIO session, verifies
that each grant resolves to a distinct physical page, writes a distinct
seed-derived payload to every page, and rereads every page only after all three
writes finish. It emits `MULTIPAGE_ISOLATION_PASS` only after those comparisons,
then performs the same DMA/PCIe drain and host-state restoration checks as the
single-page trial. The outer runner requires that marker as well as
`ROUNDTRIP_CLEANUP_COMPLETE`. `--repeat` remains a sequence of separate
single-page helper processes and does not provide this isolation property.
Allocated pages remain consumed until FPGA reset because ABI 0.7 has no free
command; choose the page count accordingly.

For repeated integrity on one page, use `--sustained-iterations 1..128`
instead of either isolation mode or `--repeat > 1`:

```sh
make platform-ddr-repeat-check \
  ARGS="--allow-ddr-roundtrip --previous-result-id VERIFIED_ID --sustained-iterations 128 --length 4096 --pattern xorshift32 --seed 0x12345678 --log-dir UNIQUE_LOG_DIRECTORY"
```

This allocates one additional page and performs 128 full-page H2D/D2H checks
with incremented seeds, followed by a deferred reread of the final contents.
The runner requires the exact iteration/page success marker and cleanup marker.
It is a bounded repeated-integrity trial, not a throughput benchmark or a
long-duration reliability qualification.

For a single read-only rejection probe beyond the monotonic allocation
frontier, use the dedicated mode:

```sh
make platform-ddr-repeat-check \
  ARGS="--allow-ddr-roundtrip --previous-result-id VERIFIED_ID --unowned-read-probe --length 8 --log-dir UNIQUE_LOG_DIRECTORY"
```

This allocates one healthy page, writes and verifies eight bytes only in that
owned page, then reads eight bytes from the next healthy page beyond the
allocator frontier. It requires DMA completion, sticky ownership error 4, and
zero returned data; it clears the error, restores the owned-page selector, and
verifies that the original page still reads correctly. The expected-page scan
is capped at 64 pages and fails closed on a map-query timeout. It never issues
a write to the unowned page. The allocation is still consumed under ABI 0.7.
**CONFIRMED on 2026-10-17:** one 8-byte read from unallocated healthy page 25
returned zero with ownership error 4, and a subsequent read from allocated
page 24 recovered correctly. The host-state restoration and bounded scope are
in the [engineering record](ENGINEERING_2026-10-17_DDR_UNOWNED_READ.md); this
does not establish live invalid-window or runtime-retired-page handling.

The first physical isolation pass used previous result ID 11, then allocated
and verified pages 12, 13 and 14. It transferred 4 KiB per page with
`xorshift32` seed `0x12345678`, observed clean DMA status `0x11` for all 45
chunks, confirmed distinct payload rereads after all writes, and returned the
allocation result ID to 14. The same-session before/after snapshots, complete
child log and host state are preserved under
`<archive>`.
This proves isolation only for those three allocated pages and this bounded
trial; it is not an all-address RAM test or sustained-integrity result.

The maximum-size 2026-10-17 isolation pass used previous result ID 15 and
allocated pages 16–23 in one session. It wrote eight distinct full-page
`xorshift32` payloads (base seed `0x13579bdf`) before rereading any page, then
verified all eight after the final write. All 120 DMA chunks reported status
`0x00000011`; payloads, boundaries and guards passed. Result ID 23/page 23 was
acknowledged, and the active DDR window returned to page 1. Before/after captures
and the complete log are preserved under
`<archive>`.
This confirms isolation for those eight consecutive allocated pages and this
bounded payload. It does not establish broad address coverage or alias freedom
across the full DDR map.

The lower-level `test-pcie-ddr.py` wrapper remains available for an endpoint
already owned by VFIO. It does not manage runtime PM or binding. Its admission
requirements follow below.

Review a particular source manifest, completed fit/assembly, all timing corners,
timing coverage, SOF hash and volatile recovery procedure before loading it.
Neither this target nor ordinary builds program hardware. The outer workflow
manages VFIO binding explicitly; neither wrapper re-enumerates PCIe or loads
an FPGA image.

The admitted endpoint is exactly `0000:02:00.0`, `1172:0001`, class `ff0000`,
already owned by `vfio-pci` in a viable IOMMU group containing only that endpoint.
Its assigned non-prefetchable 32-bit BAR0 and BAR2 must be 4 KiB and 32 KiB,
and config-space addresses must match Linux resources. Memory decode must
already be enabled and bus mastering disabled. The harness checks both the
sysfs view and VFIO config/region view before using the BARs.

The image must expose experimental CATP ABI 0.7 and DDR capability 0.2, ready
memory (degraded-but-ready is allowed), an idle reset-state DMA engine, and
`DDR_DMA_SERVICE_PRESENT` in BAR0 `0x338[3]`. That bit is wired from the Qsys
choice that connects the real DDR target. Earlier experimental ABI 0.7 images
without this bit are refused. ABI number and a successful copy alone cannot
distinguish the fallback on-chip RAM from physical DDR.

Verify the most recent acknowledged allocation result ID for the **same FPGA
boot**, then supply a strictly larger nonzero request ID. ABI 0.7 has no session
generation field, so the harness cannot independently prove that an operator's
ID belongs to this boot. Wrapping is refused. A retained unacknowledged result
must be resolved separately; this tool will not overwrite it.

Once those dependencies are satisfied, the explicit live command is:

```sh
make platform-ddr-roundtrip-check \
  ARGS="--allow-ddr-roundtrip --request-id NEW_ID --previous-result-id PREVIOUS_ID"
```

Replace both ID placeholders with verified decimal or hexadecimal values.
The command changes the volatile allocator, selector, DMA and PCI command state.

## Transfer and release contract

Three locked host pages use IOVAs `0x10000`, `0x11000` and `0x12000`, below the
diagnostic HIP's 1-MiB translation limit. The source is device-readable; the
destination and guard are device-writable. Card-local Avalon address
`0x00200000` belongs to the selected DDR page and is **not a host IOVA or BAR**.

With BME off, the tool allocates and acknowledges one or more client-1 pages,
checks each indexed bad-page-map entry, and selects pages with the DMA/window
idle. It enables BME only after validation and IOMMU mappings, writes
host-to-DDR, then reads DDR-to-host. In isolation mode it writes every page
before rereading them, checking distinct contents and page selection. It also
checks payload, source, destination tail, a full guard page and the DDR
operation-error status. Poll loops are bounded; an underlying failed
PCIe MMIO load can still hang before software can enforce its timeout.

Before releasing mappings it independently verifies BME off, DMA/Avalon idle
and PCIe Transactions Pending clear. After DONE the maintained helper waits for
aggregate DMA/Avalon idle, including the observed host path when present, and
verifies host payload visibility.
An operation that fails after GO retains its mappings without engine reset,
even when idle and Transactions Pending appear clear: those indicators alone
do not prove the failed work completed. Normal termination signals request guarded
cleanup. If quiescence cannot be proved, it enters fail-stop quarantine and
retains its process, VFIO mappings and host storage. Do not run it under a
watchdog that kills it on timeout: SIGKILL, process crashes and host reset defeat
this process-retention mechanism. Recovery from quarantine needs a separately
reviewed hardware isolation/reset sequence.

Known-good original map/window selectors and PCI command state are restored
with readback; restoration failure returns failure. An initially invalid DDR
window cannot be disabled again through this ABI, so it stays selected to the
newly allocated page and this is reported explicitly. The allocated page also
remains consumed until FPGA reset because the ABI has no free operation. DMA registers are reset to their exact idle defaults after independently
proving BME off, DMA/Avalon idle and Transactions Pending clear, before mappings
are released. Acknowledged allocation history is retained. PASS is printed only after the checks, restoration and mapping release.

Preserve the command, exit status and complete log with the source/SOF hashes,
allocation/page identity, DDR health/map evidence and before/after PCI command.
Only a live pass on the reviewed real-DDR image closes this connectivity result.
