# Raw-PMA qualification interface — experimental ABI 0.9/0.10

**Source/build contract; not hardware validated.** This is a diagnostic raw-lane
service, not an Ethernet MAC/PCS or production packet API. See the
[native engineering record](ENGINEERING_2026-10-18_QSFP_NATIVE.md) for evidence.

Shared `CATP` header version is 9 with an 8-KiB control address space, or
10 with a 16-KiB aperture when the optional temperature service is present.
Existing control/event/DDR offsets stay below `0x1000`. QSFP capability IDs 3 and 4 use
interface version 0.3, presence-only flags and disjoint windows:

| Capability | Offset | Length | Coverage |
| --- | --- | --- | --- |
| 3 / source group 0 | `0x1000` | `0x500` | Native global registers and logical lanes 0–3 |
| 4 / source group 1 | `0x1500` | `0x400` | Logical lanes 4–7 |

These source groups are not measured physical cage labels. The old ABI 0.8
reset-held consuming CSR mailboxes remain inactive in ABI 0.9. Native registers
live in a separate 125-MHz board-clock domain through generated Qsys command/
response clock crossers; a lane clock stopping does not stop MMIO service.

All accesses are aligned, little-endian, 32-bit. Registers are read-only except
native `+0x10`, which requires all four byte enables and an exact command.
Malformed/unaligned/unknown writes never enable a transmitter. Reserved reads
return zero. Read-only status/payload words do not initiate a capture.

## Global registers, relative to `0x1000`

| Offset | Meaning |
| --- | --- |
| `00` | Signature `0x3154414e` (`NAT1`) |
| `04` | Native format revision 1 |
| `08` | Eight raw lanes |
| `0c` | Monitor clock nominal Hz, 125,000,000 |
| `10` | Command; reads zero |
| `14` | Armed TX mask bits 7:0; sticky fault mask 15:8; raw host presence bit 24 |
| `18` | Receivers enabled bit 0; lease expired since last accepted arm bit 1 |
| `1c` | Eligible TX mask: reviewed route, synchronized PLL lock/calibration and reconfiguration state |
| `20` | Build-time reviewed TX route mask; default zero |
| `24` | Recognized command submissions, wrapping 32-bit count |
| `28` | Saturating malformed-write count |
| `2c` | Saturating policy-rejected command count |
| `30` | Saturating TX-fault event count |
| `34` | Last write data, including rejected writes |
| `38/3c` | Board uptime cycles low/high; high/low/high retry for a coherent live value |
| `60` | Configured lane rate, 10,312,500 kbit/s; physical frequency unmeasured |
| `64` | Active parallel bits per lane: 80 in current source; 40 in earlier lab images |
| `68` | Source cycles per heartbeat transition: 128 |
| `6c` | Clock window cycles: 16,777,216 |
| `70` | Capture timeout cycles: 125,000 |
| `74` | TX lease cycles: 125,000,000 |
| `78` | Fresh snapshot age limit: 125,000,000 cycles |
| `7c` | Source-clock activity timeout: 125,000 cycles |

Runtime integer limits are discoverable. Units are monitor-clock cycles except
as labelled. The configured serial rate is a setting, not a measured result.
Policy rejection is reported separately from malformed-write rejection; neither
can be treated as successful hardware arming merely because PCIe accepted a write.

## Commands

| Word | Action |
| --- | --- |
| `0x52585354` (`RXST`) | Enable receiver and PLL service; every TX remains held until separately armed |
| `0x53544f50` (`STOP`) | Disable RX/PLL service and revoke all TX permission |
| `0x41524d00 \| mask` | Replace/renew TX permission for an 8-bit lane mask; zero disarms TX while preserving RX |
| `0x534e4100 \| mask` | Request coherent snapshots for selected lanes; no TX change |

An arm requires RX service already enabled, synchronized host presence and every
selected lane eligible. A rejected request does not renew the lease. A fault
revokes affected lanes, records its sticky mask/count and never automatically
rearms them. Lease expiry revokes all TX permission while preserving RX.
Host/PERST assertion gates TX immediately and removes permission even for a short
host-reset pulse. Host return cannot automatically rearm TX. Reconfiguration-CPU
reset is not driven by host presence or these commands.

A transmitter's reset controller still sequences the actual analog/digital
resets. Permission is not a declaration of physical readiness or valid output.
Do not use unreviewed routes simply because the software allows selecting bits.

## Per-lane window

Logical lane `n` is at `0x1100 + n*0x100`, `0 <= n < 8`.

| Relative offset | Meaning |
| --- | --- |
| `00` | Live/result status below |
| `04` | Accepted capture sequence, wraps at 32 bits |
| `08` | Saturating rejected/busy capture count |
| `10` | Result age in monitor cycles, saturated at `0xffffffff` |
| `14` | Live synchronized PHY/reset flags below |
| `40–7c` | Immutable completed result, sixteen 32-bit words below |

Status bits: 0 completed valid snapshot; 1 capture timed out; 2 request still
owned/pending; 3 ready for a new capture; 4 RX clock recently active; 5 TX clock
recently active; 6 TX armed; 7 eligible; 8 receiver service enabled; 9 reserved;
10 completed valid result is younger than the fresh limit and RX clock is live.
A valid historical snapshot need not still be fresh. Live clocks alone do not
prove CDR lock or correct data. No result age is meaningful before a completion.

PHY flags, bits 0–11: PLL locked, TX calibration busy, RX calibration busy, CDR
locked-to-data, CDR locked-to-reference, signal detect, TX ready, RX ready,
TX analog reset, RX analog reset, TX digital reset, RX digital reset.
Individual asynchronous flags are synchronized; they do not assert a common
analog sampling instant. Bits 6–11 originate in board-clock reset sequencers.

| Result word | Meaning |
| --- | --- |
| 0/1 | Checked bits low/high |
| 2/3 | Bit errors low/high |
| 4 | Lost-lock count |
| 5 | PRBS locked bit 0, inverted polarity bit 1, checker enabled bit 2 |
| 6/7 | RX/TX clock activity age at publication |
| 8/9 | RX/TX heartbeat edges in last completed measurement window |
| 10/11 | RX/TX completed window sequence |
| 12 | Synchronized PHY flags at publication |
| 13/14 | Board uptime at publication, low/high |
| 15 | Reserved zero |

The source coherently captures words 0–5; other words are board-domain metadata
latched together at publication. The source capture precedes publication by
clock-crossing latency. Checked/error bits saturate at 64-bit maximum; lost-lock
count saturates at 32-bit maximum. Disabled, acquisition and unlocked intervals
are excluded from checked/error counts. Disabling an already locked checker
records one loss; counts survive enable/lock changes and clear on common reset.
The native lane registers incoming PMA words before checking them and registers
TX words before the PMA interface. These same-clock stages add latency but do
not establish physical interface timing until the complete fit passes review.
Statistics commit one RX clock after their accepted checker word. Checked and error
counts use the same delayed qualification bit. One final accepted word drains
after disable or loss; this does not count a disabled/unlocked input word.
Allow that RX clock and obtain a fresh coherent capture before treating
quiesced counters as final. A stopped clock cannot drain the pipeline.
Only compare deltas within one uninterrupted FPGA-reset session, and report
lock losses or saturation rather than hiding excluded intervals.

Last-window average source Hz is `edges * 128 * 125000000 / window_cycles`.
It is relative to board-clock accuracy, has roughly one heartbeat edge of
window-boundary quantization and includes any stopped portion of that window.
Require a continuously active completed window before comparing nominal rates;
window sequence zero has no completed measurement.

## Capture lifetime and coherence

A newly accepted capture increments that lane's sequence and invalidates/clears
its previous result. Read sequence/status, result words and sequence/status
again; require the sequence and result-valid/timeout bits to agree. A timeout
publishes invalid data once and **retains the outstanding handshake**. Busy
captures are rejected without reusing the sequence. The source's late reply is
discarded, after which a fresh capture can be accepted. Skip a still-pending
lane and continue independent lanes. Stopping RX can leave a timed-out request
pending until clocks return; do not reset only one mailbox endpoint to clear it.

Board power-up/reconfiguration resets both endpoints. PCIe host reset revokes
TX but does not reset native snapshot ownership or counters. A stopped source
cannot freeze the board-domain activity watchdog, request timeout or MMIO.
Physical routing/timing and host-recovery qualification remain open.

## Host tooling boundary

`make native-qsfp-tool` compiles the full-width fenced C transport only.
`scripts/native-qsfp.py` defaults to a no-hardware plan; explicit operations
require a new evidence file, matching ABI/profile, an awake isolated root,
unbound BME-off endpoint and administrative exclusion of other tools. Its
advisory lock only excludes cooperating processes. The native C allowlist does
not include the DDR map-probe read or any flash/EEPROM operation.

Receive/TX trials preserve exact PCI command state and stop their own native
activity in cleanup. Stage journals are flushed before the next stage. Hardware
TX lease expiry remains the fallback if userspace or SSH disappears. This is a
lab tool, not the production Linux driver or an unrestricted register console.

TX-trial JSON reports before/after policy words and whether permission and host
presence were observed active at both samples. These endpoint observations do
not prove uninterrupted permission between samples. Per-lane `counted_intervals`
report checked/error/loss deltas and the error ratio over counted bits only;
zero checked bits has a null ratio. Invalid/stale/stopped captures, sequence
discontinuity, saturation, regressing counters, nonincreasing timestamps or
inconsistent deltas produce an explicit unusable reason. Rate estimates use
board-domain publication timestamps, which follow source capture with CDC
latency. Endpoint pattern/polarity observations do not prove continuous lock,
physical cage routing or Ethernet operation.

Host results also include the shared read-only `platform_health_word` from
`0x300`; the first native startup check uses this word instead of a bulk BAR
dump that would touch consuming query registers. This observation does not
make unimplemented board telemetry available. TX trials wait up to 10 ms,
limited to one eighth of the lease, before their initial counted snapshot.
Acquisition still depends on measured PHY/checker status; the delay itself is
not evidence of lock. Policy observations report lease expiry or revocation.

Every host operation also reports a coherent high/low/high board uptime read
bracketed by host monotonic nanoseconds. Counter-high rollover is retried with
a finite bound. Comparing two samples in one FPGA session permits an average
monitor-rate estimate relative to the host clock, with uncertainty from the
read windows; this is not an externally calibrated frequency measurement.

The unchanged interface revision carries an explicit word-width field. Host
tools accept only reviewed 40-bit and 80-bit profiles and compute counter
alignment from that field; other widths are rejected. Current 80-bit source
keeps the same serial rate and nominally halves the word-clock frequency.
Exact native80 images have since passed both-direction/concurrent PRBS on our card; see [current evidence](../VALIDATION.md).

The host lab tool additionally recognizes the exact ABI 0.10 directory and
requires the assigned BAR size to match the header (8 or 16 KiB). Its optional
`--operation temperature` performs ordered reads through the separate C
`catapult_temperature_read32` allowlist, restricted to `0x2000..0x203c`; it
issues no native command. The existing native read/write allowlists remain
unchanged. The older general BAR reader only admits 16 KiB through an explicit
internal opt-in; legacy capture paths retain their own image checks. Default
invocation still makes no hardware access. These are fake-device/source-review
results, not hardware transport qualification or permission to load an image.

## Bounded extended host diagnostics

The host tool adds `tx-soak` and `tx-expiry` for the measured ABI10/native80,
route-mask-255 profile. They use the existing ordered ARM/RXST/SNAP/STOP
allowlist; neither changes FPGA firmware, exposes new MMIO writes or enables
DMA. Both require independent valid die telemetry below the temporary 60 C
lab guard before RX/TX startup. They are diagnostics, not a production thermal
or link-management service.

`tx-soak --duration N` accepts 1..60 seconds with a 0.1..2-second hardware
lease. It renews at one fifth of the lease and refuses another ARM if host
scheduling exceeded half a lease or current policy/expiry status is no longer
active. Fault/rejection counters must remain unchanged. Temperature and coherent
PRBS intervals are sampled about once per second. Expected receivers follow
our measured logical mapping n XOR 4; each interval requires fresh data, lock
at both endpoints, consistent polarity, positive bit count, zero bit-error and
lost-lock deltas. A missed renewal cannot be hidden as continuous traffic by
rearming. The event journal retains partial observations on failure.

`tx-expiry` deliberately waits 1.25 hardware leases without renewal, then
requires TX permission zero, lease-expired set, RX still enabled, and unchanged
fault/rejection counts. The outer transport always attempts STOP for its owned
session and restores the exact original PCI command on success/failure. A
subsequent separately admitted TX operation tests recovery on the same image.
The hardware lease remains the fallback on process/SSH loss; host scheduling
and a dead PCIe endpoint remain separate recovery limitations.

Offline evidence: 24 native transport/protocol tests plus 12 fake-clock
extended tests, including corruption/sensor/stall/revocation and cleanup cases.
Physical soak/expiry acceptance must be recorded against its exact image and
procedure; host simulation alone is not card evidence.

The completion of each ARM round trip is also deadline-checked; a delayed
command cannot return continuous-success merely because it rearmed an expired
lease. Production conditional renewal/session identity remains a hardware
interface requirement; see the [measured expiry/soak record](ENGINEERING_2026-10-18_QSFP_SOAK.md).
