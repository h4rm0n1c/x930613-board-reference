# Experimental DMA transport discovery

This is a bounded lab interface, not the production queued-DMA ABI. Its
implementation is **CONFIRMED in source/host tests** and a bounded combined
Gen2x1 hardware trial; production qualification remains open. Prior measured transfers used explicit native-width
profiles and are recorded separately in [STATUS](../VALIDATION.md).

## Host queue boundary

The current hardware profile exposes one DMA command register set. The
validated host helper programs one bounded command, polls `DONE`, then waits
for the DMA/Avalon path to drain before reusing it. The separately verified
MSI path carries queued health events; it does not identify DMA completions.
Therefore the first Linux DMA-API implementation should accept a bounded host
software queue and dispatch one command at a time. It must keep each mapping
and DDR page owned until completion is verified, and quarantine them after an
uncertain post-GO failure. This provides a usable asynchronous host API without
claiming that the hardware already has a descriptor ring or concurrent DMA
engines. A hardware ring, per-request completion identity, and DMA-completion
interrupts require a versioned card-side interface and separate qualification.

PCIe capability type1/instance0, interface0.2, declares the read-only suffix
of the existing64-byte discovery header. Its directory window remains zero;
these fields are part of the header, not another overlapping register window.
Global ABI numbers and the other capability records remain unchanged.

| BAR0 offset | Meaning |
| --- | --- |
| `0x2c` | `0x31414d44`, little-endian `DMA1` |
| `0x30` | Native DMA beat bytes:8 or16 |
| `0x34` | Maximum lab command length:127 native beats (1016 or2032 bytes) |
| `0x38` | Native access control bit:bit10 for8 bytes, bit11 for16 bytes |
| `0x3c` | Diagnostic host IOVA limit:1 MiB, exclusive upper bound |

The limit is a conservative lab-profile restriction, not a claim of maximum
hardware burst throughput. The stock DMA masters still reach HIP Txs at0 and
the4-KiB owned-page DDR aperture at0x200000. DDR bytes are not CPU BAR memory.
Ownership, healthy-page checks and DMA lifetime remain separate obligations.

The maintained build extracts read/write/byte-enable/burst port widths from
the initial generated `pcie_x1_dma_0.v`, passes the supported native width as
`DDR_DMA_NATIVE_BEAT_BYTES`, then checks it against the final regenerated core
before fitting. Missing, inconsistent, unsupported or changed port widths stop
the build. `dma-transport-profile.json` records the resulting profile. A width
is never inferred merely from the global ABI or an old SOF filename.

Manual/legacy generation with width0 and images without the DDR DMA target
retain PCIe interface0.1 and zero suffix words. That does not establish the
native width of an old image. Old ABI0.7/0.8 lab helpers retain their explicit
exact-image profile obligation; a new interface0.2 profile must match the helper.

`read-platform-control.py` decodes/validates the advertised suffix. The VFIO
helper checks beat size, access encoding, chunk size, host aperture, capability
flags and DDR-service presence before IOVA publication or bus mastering.
Combined ABI0.11 with16-KiB BAR0 requires interface0.2; old combined packet
images without the profile are rejected. This does not authorize a live test.

Host-only build/plan commands:

```sh
make platform-ddr-combined-tool128
build/pcie-ddr-combined128 --plan
python3 scripts/test-pcie-ddr.py --plan --control-bytes 16384
```

An explicitly invoked lab transfer may use that helper with
`--control-bytes 16384`, after separate image/hardware review and exclusive VFIO
ownership. `run-pcie-ddr-workflow.py --control-bytes 16384` now supports guarded
binding, exact BAR restoration and finite native128 lab transfers for the same
combined profile. It requires an independently captured matching profile and
packet TX unarmed with no active/pending/test session before binding, and
checks those conditions again after successful teardown. It never issues a
packet command. A rejected pre-bind check restores root PM; uncertain child
or cleanup state retains VFIO/root ownership. The caller still owns exclusive
control/reset access. Twenty-one workflow fixture groups pass; live combined
traffic and simultaneous packet/DMA operation remain unqualified.

# DDR response settling

The maintained `ddr_dma_client_cdc` now synchronizes the response toggle through
three stages and captures the held payload on the fourth source edge. That
provides at least three complete source periods:12 ns at the supported250-MHz
maximum PCIe core clock. The generated SDC sets setup multicycle3 and exempts
only bundle hold. TimeQuest's max-delay exception includes clock latency, so
the clock-relative budget is6 ns and independent raw-delay review requires
at most8 ns, leaving a nominal4-ns protocol margin. The first combined fit's
8-ns exception allowed8.686 ns raw delay and was rejected. A fit must still
prove actual path delay, clock
frequency, register ownership and reset behavior. This is a real extra cycle
of settling, not just a constraint change. Request timing is unchanged.

The response remains registered and stable under backpressure; either reset
cancels pending or published data. Simulation checks minimum launch-to-capture
time and reset during the extra settling interval. The old bridge fails the
new minimum-time regression. It remains a single-outstanding correctness
bridge; production throughput needs queues/multiple outstanding requests.

# Registered DMA boundaries (source increment; not hardware qualified)

Maintained DDR-DMA builds add observed two-entry command FIFOs on both the
2-MiB host route and4-KiB owned-DDR route. Each uses registered occupancy for
input backpressure and a registered read-response path. Downstream waitrequest
changes only the small read-pointer/count state, not a wide data-register
enable. The earlier installed bridge's skid-buffer enable appears in rejected
timing paths; the revised DMA FIFO is owned RTL with no vendor simulation
dependency. The control route retains a native-width ingress bridge plus a
32-bit CSR bridge after width conversion.

The latest source uses two explicit register vectors, preloading only a free
slot even when no command is asserted. Acceptance alone advances publication;
occupied slots are never overwritten. Payload/address/burst/byte-enable outputs
are unspecified while idle; read/write strobes are zero. Empty gating therefore
does not drive a wide command bus. A registered busy summary is conservative
through an extra idle cycle, with current request/response assertions still
holding the interlock. Postmap review requires zero inferred queue block memory.
The latest source registers local admission readiness:
reset assertion asynchronously inhibits input, and release waits for the first
local clock edge before a request can be accepted on a later edge. This removes
shared-reset combinational routing through backpressure into the DMA FIFO.
The held-request reset-release test passes at64/128 bits in both simulators;
it preserves cancellation semantics and does not prove downstream DMA drain.

The next source revision also removes live command-validation terms from
`s_waitrequest`. Backpressure depends only on registered admission readiness,
queue occupancy and sticky fault. This breaks the measured translator/router
→ invalid-command → backpressure → vendor DMA FIFO-enable path. A malformed
handshake can be consumed at the bus boundary but is never published into the
queue or counted as memory work. It latches a protocol fault on that edge;
there is no fabricated read completion, and sticky fault/busy require retained
ownership/quarantine rather than treating the request as successful. Valid
already-queued commands can still drain without duplication. This is a
source/simulation change, not fitted or hardware acceptance. The paired fixture
checks zero/oversized read and initial-write bursts, simultaneous read/write,
registered readiness, retained faults and draining previously owned work.

All BAR0 services share the native ingress without altering addresses or their
board-clock crossings. BAR2 has an independent native ingress supporting
128-beat bursts/eight pending reads; CRA, DMA CSR and inventory addresses remain
unchanged. These are source/simulation results, not fitted timing qualification.

Native burst support does not imply crossing mapped-agent boundaries. The
generated BAR2 router retains the command's initial destination throughout a
burst. Host software must split requests between distinct CRA, DMA and inventory
apertures; the separate16-byte inventory PIOs are not one contiguous bursting
register bank. Offline CRA-model reads pass1/4/127/128-beat bursts with exact
native-lane ordering under stalls. This does not qualify physical CRA registers
or PCIe reads. [Probe evidence](ENGINEERING_2026-10-19_COMBINED_PROFILE.md).

DMA widths stay native, the HIP's eight-pending-read declaration stays in place,
and the owned DDR aperture stays at0x200000. `PLATFORM_DMA_HOST_PIPELINE=0`
retains legacy/manual DMA routes; enabling it requires generated DMA ports and
adds both observers. `HOST_PIPELINE_PRESENT`/`DDR_PIPELINE_PRESENT` default0
ignore/terminate their respective health inputs for legacy target instantiation.

Accepted writes remain busy until downstream delivery; reads remain busy until
their response beats are delivered. Incomplete write bursts also hold busy.
Accounting uses separate16-bit issued/completed counters and register enables,
so command validation does not feed two arithmetic stages before the fault
register. Normal cumulative counter rollover preserves outstanding debt;
paired64/128-bit tests each transfer66,040 beats in both directions without
reset. A high-half debt guard faults before ambiguous full-range rollover;
legal catalog traffic is bounded to8*128 read beats and a few buffered writes.
This extends existing status0x338 bit2 and the page-selector interlock. A
latched accounting fault inhibits new commands, holds busy and reports error15
when no earlier DDR error takes priority. Ordinary DDR error-clear cannot clear
the host observer's fault. Reset cancels state; it is not a DMA drain proof.

The busy indication covers these added queues and the DDR client. It does not
prove downstream Qsys-adapter/HIP posted queues drained or host visibility;
DMA-engine idle and successful payload/ordering checks remain separate duties. The helper therefore waits for aggregate idle after
DONE and verifies host payload/guards before success. A failed operation after
GO retains mappings without resetting the engine, even if idle and PCIe
Transactions Pending appear clear. Production queued DMA/posted-write recovery
still requires separate qualification. The refreshed `combined-platform-trial-uqyqvy2q` package includes this helper
and passes its frozen offline checks; no candidate SOF is staged and separate
exact-image/hardware review remains required.

# Generated DDR-fabric integration test

`scripts/sim-generated-ddr-fabric.sh <reviewed-synthesis/submodules>` is an
explicit non-programming test. It uses the actual generated128-to64-bit
width/burst/arbitration/response fabric, the owned DMA queue and DDR Avalon
target, and a stalled single-outstanding DDR backend model. No IP generation
or hardware access occurs. This complements the generated-DMA-core test,
whose DDR fabric is modeled.

**CONFIRMED simulation:** `build/generated-ddr-fabric.4dH8Xz/` passes48 cases:
1/4/127 native beats across16 backend-stall phases, alternating full/partial
byte enables. Each write is checked in64-bit memory words and read back through
the actual response combiner. All cases retain aggregate busy until the final
modeled writes are issued and completed; no premature idle was observed.
This is not a universal adapter-drain proof. It excludes HIP/PCIe transactions,
the AFI crossing, allocator/ECC behavior and physical DDR.

Verilator passes with diagnostics scoped to the unmodified generated/vendor
files; owned RTL/test warnings remain fatal. Icarus is explicitly **SKIPPED**:
its parser rejects the vendor width-adapter assignment patterns. Input hashes,
the conservative generated-library manifest, build and case logs are retained.
Preserved source and test library (internal record, not published).

# Combined physical milestone — 2026-10-19

Exact native128 image `4b42e9d9224a922fe0d448648a0ddc92c41387a2af3406db75e26d10ca0c96e5`
passes the required positive four-corner timing/raw-bound/pin/clock review
within the stated lab coverage limits. A corrected generic ABI10/11 capture
reader allows the exact16-KiB combined helper/workflow to operate. Physical
64-byte roundtrip, eight-page isolation and128 full-page integrity iterations
pass with complete cleanup, interleaved with eight correct packet batches
and valid31–34C temperature. Exact baseline restoration passes. This does not
establish simultaneous traffic, queued production throughput or general reset
recovery. [Exact result](checkpoints/2026-10-19-combined-ready-hardware.json).
