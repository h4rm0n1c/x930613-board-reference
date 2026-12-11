# Experimental independent-lane packet service — revision1

Control ABI0.11 advertises packet interface0.4 for QSFP capability types3/4,
with the same disjoint windows1000h–14ffh and1500h–18ffh used for lane grouping.
The service signature is **PKT1**, distinct from raw-PMA NAT1. The16-KiB BAR
also contains the independent temperature peripheral at2000h. Capability flags
advertise implementation only; they do not claim packet link readiness or
hardware qualification. The source-selected second PCIe HIP remains absent.

This service composes `qsfp_baser_frontend`, the reusable
[`ethernet_packet_bank`](PACKET_STREAM_INTERFACE.md), existing transmit-lease
policy and a bounded application test client. It is eight independent10GBASE-R
lanes, not bonded40GbE. The demonstrator connects each lane to a generated/
checked frame client; later applications can replace those clients using the
existing per-lane packet interfaces without changing MAC/PCS support.

## Board and clock boundary

Control runs on the independent125-MHz board clock. An integer-N fabric PLL
derives156.25 MHz from the same644.53125-MHz QSFP reference (8/33), preserving
the vendor-required0-ppm relative TX frequency error. One global clock feeds
all eight MAC/application and TX/RX core interfaces; RX uses the generated
clock-compensation FIFO. The257.8125-MHz PCS/PMA output must not be used as
the64-bit XGMII clock. Fabric PLL lock participates in TX eligibility. The PHY reset controllers, shared reconfiguration and
physical serial pin groups retain the previous reviewed routes. Packet mode
still requires composed clock/reset/CDC timing and serial-DAC qualification.
The PCS model used for integration simulation is explicitly not vendor/serial
evidence. No module GPIO, I2C, external clock-generator or storage writes exist.

RXST releases PLL/RX sequencing. Physical transmit permission is separately
armed under the existing finite lease. PHY transmission of IDLEs precedes packet
admission; packet admission additionally requires PHY readiness, a live lane
clock and consecutive PCS block-lock samples. Host absence, STOP or expired
lease revokes permission. A per-lane admission failure flushes that lane, leaving
other board services outside its reset scope. Existing production requirements
for thermal policy, session identity, conditional lease renewal and extended
fault qualification remain open; reuse of the lab ARM mechanism is not closure.

## Register window

Offsets below are relative to BAR0+1000h. Reads are aligned32-bit words with
registered Avalon responses. Only full-byte-enable command writes at10h are
accepted. Other writes increment a malformed-write counter and do not drive
board signals.

| Offset | Read value |
| --- | --- |
| 00 /04 /08 /0c | PKT1=31544b50h / revision1 / eight lanes /125000000-Hz monitor |
| 14 | Armed mask7:0, sticky policy-fault mask15:8, host presence24 |
| 18 | RX enabled0, lease expired1 |
| 1c /20 | Eligible transmit mask / explicitly routed mask |
| 24 /28 /2c /30 /34 | Submitted commands / malformed writes / policy rejects / policy faults / last write data |
| 38 /3c | Monitor uptime low/high32; separate reads are not an atomic64-bit acquisition |
| 40 | Rejected test starts |
| 44 | Active test mask7:0, pending-start mask15:8, test-session latch16 |
| 48 /4c | Synchronized packet-admission mask / current one-bit test token |
| 60 /64 /68 | Serial rate10312500kbit/s /64-bit packet words / frames per batch16 |
| 6c /70 /74 | Clock-observer window / capture timeout / TX lease, all monitor cycles |

Commands at10h: RXST=52585354h; STOP=53544f50h;
ARM=41524d00h OR lane mask; SNAP=534e4100h OR lane mask;
TEST=545354ffh. TEST requires all eight lanes admitted, no prior test session,
no outstanding start acknowledgements and no active clients. STOP clears the
session latch. At each lane, the request waits for separately synchronized
session permission, admission and an idle client before starting and acknowledging.
After16 running lane-clock edges without those conditions, it acknowledges a
rejection. An acknowledgement alone is not acceptance: check the captured
accepted bit and matching token. A stopped lane clock cannot complete this
handshake until restored. The eight-lane requirement deliberately matches the measured
same-card DAC topology. Individual-lane and arbitrary network peers are not
supported by this demonstrator command.

## Per-lane captures

Lane n lives at relative100h+n*100h. Two independent held-data mailboxes capture
packet-bank health and test-client results. The service starts both only when
both are ready; a busy request is rejected and counted. Both snapshots must be
valid for the same accepted capture sequence before use. They are not sampled
on one simultaneous lane edge, and different lanes are not globally simultaneous.

| Lane offset | Contents |
| --- | --- |
| 00 | Packet-valid0, test-valid1, packet-timeout2, test-timeout3, packet-busy4, test-busy5, packet-rejected pulse6, test-rejected pulse7, synchronized test-active8, start-pending9, clock-live10, synchronized admission11 |
| 04 | Accepted capture sequence |
| 08 /0c /10 | Clock age / observed heartbeat edges / clock-window sequence |
| 14 /18 | Packet publication time low/high32; test publication has independent validity |
| 1c | Rejected capture count |
| 40–68 | Eleven packet-health words, as defined in [packet stream contract](PACKET_STREAM_INTERFACE.md) |
| 80 | Test flags: active0, TX batch submitted1, complete good batch2, partial TX frame3, start-rejected pulse4, sticky failed5 |
| 84 /88 /8c /90 | Frames submitted / received / bad received / observed aborts |
| 94 | Test start-rejected pulse0, acknowledged start token1, last start accepted2 |

Capture age and clock age matter even when the saved valid bits are set. Timed-
out handshakes retain their busy state until a late acknowledgement is discarded;
they cannot publish that old data as a new successful capture.

## Bounded frame client and verification

One batch submits16 Ethernet frames per lane, cycling lengths64,128,512 and1518
bytes excluding FCS. It uses locally administered destination/source addresses,
EtherType88b5h, a signature, source-lane ID, sequence and deterministic byte
pattern. Each receiver expects source lane(n XOR4), the measured DAC pairing.
The MAC adds/checks FCS; the client checks every delivered byte, keep/last
boundary, sequence and expected length. This is a local diagnostic protocol,
not a general Ethernet peer, Linux network interface or throughput benchmark.

Stalls preserve TX data. A canceled partial TX input retains its original tail
until the queue can drain it; a new start is rejected while that tail remains.
STOP is transmit revocation, not proof of packet delivery, DMA drain or safe
host-memory release. No host DMA is performed by this client. A canceled batch
may require link restoration to drain an old tail before another start can be
accepted; software must treat a rejected/unaccepted token as a failed attempt.

`packet-qsfp.py` validates capability versions and signature before the first
write, uses finite waits and conservative lease-renewal timing, checks fresh
capture sequences and accepted test tokens, verifies every lane, then requests
STOP in cleanup. Acceptance requires enough MAC-queued/received frames and
zero retained drop, malformed-frame, overflow, FCS and underflow counters.
Historical errors still fail this clean-integrity lab trial after lane recovery;
the reusable bank retains its independent recovery behavior. It accepts injected ordered read/write functions; the caller
must supply exclusive mapping/reset ownership. Its CLI is saved-file/plan only.
`packet-qsfp-mmio32.c` provides a separate full-width ordered lab API with
16-KiB mapping checks, read/command allowlists and basic ABI11/PKT1 checks
before writes. Host-RAM fixtures and the first physical128-frame batch pass;
repeat/rearm remains unqualified. This is not a Linux driver. Transport blocking and PCIe recovery remain separate
qualification concerns.

Paired frame-client simulation covers corrupt data, stalls, bounded submission,
overlapping start, flush/tail drain, receive abort and reset recovery. Independent
Python checks emitted headers, byte order, sequence, payload and all four frame
lengths. Paired service simulation composes all eight real MACs with a modeled
XGMII DAC boundary, control rejection, capture/result tokens, lane isolation,
host-loss revocation and restart. Host protocol fixtures reject incompatible
images, stale captures/tokens, bad results, delayed ARM and startup timeout.

A protocol batch deadline raises `PacketTimeout` (a `TimeoutError` subclass).
Before STOP, its `diagnostics` contains policy/active/pending/token state and a
best-effort fresh lane capture with a separate50-ms budget. This issues only
SNAP, never ARM or TEST, and does not extend the TX lease. `capture_fresh` must
be true before interpreting the captured counters as this failure's evidence;
otherwise `capture_error` explains why they are unavailable. Diagnostic results
never turn a failed batch into success. STOP still runs after capture failure.
An arbitrary transport exception does not initiate this extra diagnostic path.
A completed but failed verification raises `PacketVerificationError` (a
`ValueError` subclass), retaining that exact fresh result in `diagnostics`.
It performs no second capture and does not change acceptance. Callers must
preserve these diagnostics before reporting failure; the guarded trial helper
also saves partial operation results before restoring its PCI command state.

Actual generation, fit, review and any physical trial results belong in the
[engineering record](ENGINEERING_2026-10-18_PACKET_SERVICE.md).


Optional `run_test(..., observe_lifecycle=True)` adds coherent captures after
RX/PLL startup with TX unarmed and after admission before TEST, alongside the
normal final capture. Each stage is labeled measurement-only and records
policy/active/token state; historical test flags in these stages are not a new
batch pass. These SNAP commands add observational delay without clearing
counters, altering FPGA logic or relaxing the final retained-error check.
Timeouts and failed verification retain all completed lifecycle captures.
Cleanup failures also preserve the primary failure and already-fresh result.

`run_test(..., counter_scope='active_interval')` opts into workload-interval
verification and automatically enables those lifecycle captures. The default
`counter_scope='retained'` keeps the original strict zero-retained-errors test.
The pure `verify_interval(final, admitted_before_test)` requires exactly the
requested TX/RX frame deltas on every lane, zero new error/admission events,
ready/lock/permission at both boundaries, fresh accepted payload results, a
flipped test token and successor capture sequence. Decreasing or saturated
counters fail verification. Exclusive ownership and reset exclusion remain
caller obligations; two snapshots cannot prove absence of every reset.

Interval results label `verification_scope`, retain all raw cumulative words,
and expose `retained_all_passed`, `pre_session_errors_present` and per-lane
`retained_passed`, baseline errors and deltas. An interval pass can coexist
with a retained fault; callers must report both. No counters are cleared.
Twenty host test groups pass, including an actual-card before/after fixture;
offline replay passes all34 captured physical intervals (4352 frames), with
33 retained passes and one retained failure localized before ARM/TEST. This
is replay evidence, not a live execution of the new API selection.
