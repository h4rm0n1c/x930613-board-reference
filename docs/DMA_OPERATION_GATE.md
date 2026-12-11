# DMA operation completion gate

This source-only RTL increment applies the shared queue, completion and fault
ownership rules to the current Catapult DDR target and the planned native HIP
descriptor streams.

## Contract

**Coordinator admission contract:** `page_owned_ok` is an admission
check. A future page-specific request/acknowledgement exchange must echo both
page and request ID, and return the AFI map generation. AFI must increment a
map generation on every ownership or health/retirement change and synchronize
its Gray-coded representation to PCIe. PCIe may assert admission only for the
current selector and request ID when the returned generation matches the
synchronized current generation. Selector or observed generation changes clear
admission until a fresh matching response arrives. This CDC necessarily has a
synchronizer delay; it is not an instantaneous cross-clock revocation.

A change overlapping an admitted transfer is handled by the AFI per-request
owner and retirement checks and the target's sticky DDR error, joined by the
DMA gate into the operation result. The host must treat a failed transfer's
buffer as invalid. **UNVERIFIED:** complete protection for every possible
retirement timing and all already-posted PCIe writes requires a composed test;
a write already emitted cannot be recalled. The standalone owner proof and Gray-generation exchange are not yet wired into the board platform.


Each controller direction has a one-entry descriptor holding buffer. Ready is
solely the inverse of that buffer's full bit, independent of valid, the other
source, mailbox, and operation state. The generated example controller's
ports declare readyLatency 0 and connect directly, but its ready-first FIFO
state machine can emit a descriptor three clocks after sampling ready. The
buffer captures that pulse; simulation fails if a source emits while its slot
is full. Both slots may fill together, while the existing round-robin gate
accepts only one operation and holds the other through completion and mailbox
acknowledgement. A slot is released on gate acceptance, including rejection.
The separate gate-to-HIP streams use the generated readyLatency-3 adapters.


The native wrapper requires both `window_valid` and `page_owned_ok` in the
PCIe application clock domain. An invalid or unqualified selected page is
rejected before descriptor forwarding with status FAILED, fault source DDR,
and completion error code 9 (`PAGE_ACCESS`). Qualification is checked again
while the descriptor waits for the Qsys adapter. If it falls after acceptance,
the operation is marked failed even if it rises again; selection remains locked
until the HIP status and target drain are joined. A timeout after acceptance
remains UNCERTAIN and requires recovery proof. The target also blocks new
requests when qualification is absent and retains its own sticky error.
Revoking ownership after launch cannot recall a PCIe write already emitted.

`page_owned_ok` is an explicit integration input, **not an existing single
Gen2 service output**. The future platform connection must qualify the exact
selected `window_page` using the maintained memory service's initialized
`map_ready`, `allocated_page_limit` (page below the allocation frontier), and
`map_probe_response_valid`/`map_probe_bad` health lookup, and exclude active
retirement barriers. It must synchronize the page-specific result into the
PCIe clock domain, invalidate it on selector change, reset, retirement or loss
of health, and hold the selector and proof coherent through drain. The real
memory service remains the per-request backstop. Until that connection is
implemented and verified, the standalone exported input must be driven low
when no proof is available; the Gen3 platform has no enabled DMA integration.


`dma_operation_gate` accepts one descriptor at a time. It takes the descriptor
ID from bits `[153:146]`, retains the host-supplied generation, clears the
target's sticky DDR error in a separate cycle, then presents the descriptor to
a normalized valid/ready wrapper. The wrapper must translate Quartus 25.1's
three-cycle descriptor ready-latency declaration; this module does not
reinterpret the HIP stream protocol. Admission waits for the target to be idle,
and the target/error latch must be exclusive to this DMA operation path while
the command is active.

The caller normalizes the direction-specific HIP status to ID plus success.
The gate ignores nonmatching IDs. It reports `DONE` only after a matching
successful HIP status, DDR target idle, and no DDR error. HIP failure or a
drained DDR error reports `FAILED`. A submission timeout before descriptor
acceptance reports `FAILED`; a HIP-status or DDR-drain timeout after acceptance
reports `UNCERTAIN`.

`dma_hip_status_normalizer` implements the status mapping from the generated
Quartus 25.1 native-HIP RTL: read status uses ID `[7:0]` and completion bit 8;
the read status-valid pulse also covers failure, flush, abort and pause, so a
valid status with bit 8 clear is not success. Write status uses ID `[7:0]`,
error bit 18, and a valid pulse at final posted-TLP emission. A write with bit
18 clear is a successful HIP-side emission result; it does not prove that host
memory acknowledged the posted write. Direction selects which status stream
can complete the active operation. This is **CONFIRMED from installed vendor
RTL**, not from a card DMA run.

`dma_native_hip_gate` is the Qsys wrapper. It arbitrates the example controller's
read and write descriptor streams, accepts at most one operation at a time,
routes the held descriptor to the matching HIP direction, and passes each raw
HIP status word unchanged back to the example controller. It also replaces the
example's on-chip RAM with the maintained Catapult `ddr_dma_avalon_target`.
The target's sticky error, clear pulse, and real busy/drain state feed the
operation gate directly. The target exposes the existing 4-KiB selected-page
window and 64-bit DDR client; Qsys converts the two 256-bit HIP DMA masters
to the target width and splits unsupported bursts. BAR4 is disabled. Page selection, DDR client
service status, recovery proof, host session generation, and checked completion
remain explicit top-level interfaces. No page may be selected until the
allocator and page-health service own and validate it.

The wrapper also provides a one-entry host completion mailbox at BAR2 offset
`0x200` in the standalone Gen3 seed. Its Avalon CSR uses byte offsets:

| Offset | Access | Meaning |
| --- | --- | --- |
| `0x00` | read/write | Session generation; writes accept a 16-bit value with all byte lanes enabled. |
| `0x04` | read | bit 0 operation active; bit 1 completion pending. |
| `0x08` | read | Completion sequence number. |
| `0x0c` | read | Completion info: ID `[7:0]`, status `[9:8]`, fault source `[11:10]`, DDR error `[15:12]`. |
| `0x10` | read | Generation captured for the completed operation. |
| `0x14` | read/write | Read sequence; write the same full 32-bit sequence to acknowledge. |
| `0x18` | read | ABI magic `0x31414d44` (`DMA1` in little-endian byte order). |

The mailbox holds one completion and blocks new submissions until the host
acknowledges that sequence. This prevents an interrupt-free polling driver from
missing completion while it is delayed. The register interface and wrapper
simulation are source-level evidence; no host driver or PCIe BAR transaction
has exercised this ABI yet. Sequence wrap, reset recovery and integration with
the maintained product BAR map remain acceptance work.

The reproducible Qsys-only build is `make native-gen3-ddr-generate`. It applies
`scripts/route-native-gen3-dma-gate.py` to a fresh copy of the installed
Quartus 25.1 `pcie_de_ep_dma_g3x8.qsys` seed. The gate's streaming interfaces
declare `readyLatency=0`; Qsys inserts its standard adapters between the gate
sources and HIP descriptor sinks declared with `readyLatency=3`. The on-chip
RAM is removed. The HIP read and write masters reach the Catapult page-window target through
a generated 256-to-64-bit width adapter; BAR4 is disabled.
The HIP CRA, config, and interrupt interfaces remain unresolved. The exported
DDR/page/recovery interfaces are not connected to the maintained allocator or
AFI service. The mailbox is routed at BAR2+`0x200`, but is not integrated with
the product BAR ABI or a host driver. The target has a 4-KiB window; allocator ownership still requires platform integration. The Qsys parameter uses a 25,000,000-cycle (100 ms at the
seed's 250 MHz application clock) integration timeout; the final limit must
match the product's transfer-size and recovery contract.

After `UNCERTAIN`, the completion record is held until consumed, and new work
stays blocked until the caller asserts `recovery_quiesced` while the DDR target
is idle. That input is a trusted proof from the HIP/reset wrapper; it must not
mean merely that a timeout expired or that software requested reset. A reset
clears the gate into quarantine. The host driver must use its session
generation to mark old outstanding buffers uncertain; the gate cannot recreate
a completion record that a device reset erased. Do not reuse HIP descriptor
IDs across a reset until stale traffic is drained or the HIP is known quiescent.

## Verification

`make dma-operation-gate-sim` runs paired Icarus and Verilator tests. They cover
ready/valid admission while DDR is busy, clear-before-launch, successful HIP
status followed by delayed DDR drain and a late DDR error, HIP failure, stable
completion under backpressure, stale status IDs, missing-status timeout,
quarantine release only after recovery proof, and reset quarantine. A separate
normalizer test covers read success/error, write success/error, direction
selection and stale status on the inactive direction. The wrapper test checks
read/write arbitration, descriptor stability under backpressure, raw status
passthrough, DDR drain, host session generation, and reset quarantine. These
tests are host-only and never program hardware.

This Qsys subsystem now routes the installed example controller through the
gate and routes both native DMA local-memory masters through the maintained
Catapult DDR target. `make native-gen3-ddr-generate` confirms Qsys generation,
the two three-cycle HIP descriptor adapters, and the shared 256-to-64-bit
Avalon width adapter. A paired wrapper simulation exercises a real DDR-target
write held in flight while HIP completion arrives, then confirms completion
waits for target drain. This is source/generation/simulation evidence only. The
subsystem still has unresolved vendor control/configuration interfaces, lacks
the allocator/AFI and host ABI integration, and has no native-HIP fit or
physical DMA result.

**Retirement linearization (coordinator decision):** An operation whose last
DDR access completed before retirement took effect in the AFI domain is
ordered before that retirement, even if PCIe completion is reported later.
DDR accesses issued after retirement takes effect are rejected by the AFI
per-request guard; the target reports the error and the gate must publish a
failed completion. The host treats the failed buffer as invalid. An isolated
Icarus probe observed successful completion when the last DDR access had
already drained before retirement; under this ordering that result is correct.
The Gray synchronizer reports generation changes after its synchronization
latency, so this proof is an admission check rather than instantaneous
cross-domain revocation.
