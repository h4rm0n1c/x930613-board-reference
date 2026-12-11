# Lane-local packet stream contract — source revision 1

The owned modules are `hardware/ethernet/rtl/packet_frame_queue.sv`,
`ethernet_packet_lane.sv`, `ethernet_packet_bank.sv` and
`qsfp_baser_frontend.sv`. Paired simulation and bounded physical DAC frame
integrity now pass; repeated reset/startup health qualification remains open.
The experimental host CSR interface is [packet ABI0.11](QSFP_PACKET_ABI.md),
not a Linux network driver. [Measured integration state](ENGINEERING_2026-10-18_PACKET_SERVICE.md).

## Stream and clock boundary

Each packet lane has a single explicit fabric clock, synchronous link/enable
inputs and an active-low reset. The current BASE-R frontend supplies one
reference-derived156.25-MHz fabric clock to all eight lanes and both TX/RX core
interfaces, with the generated RX clock-compensation FIFO. The257.8125-MHz PCS
output is unsuitable for64-bit XGMII. Routed PLL/clock/constraint checks and
bounded physical frame transfers pass on the reviewed image; vendor timing
coverage remains incomplete. Other-clock applications need an explicit frame-
aware crossing. These queues do not implement a clock crossing.

Data is 64 bits, with eight byte keep bits and byte zero in bits 7:0. A beat
transfers on valid AND ready. Keep is all ones before the final beat; final
keep is nonzero contiguous low bits. Last marks frame end. An input error on
any accepted beat makes that entire frame invalid, even if its final beat is
clean. Reset discards all state and must reset downstream frame assembly too.

The queue reserves one fixed slot when a frame starts. Only a complete,
valid frame becomes visible to its consumer. Default geometry is four slots
of 256 words (2,048 bytes maximum per frame, excluding FCS at the MAC boundary).
Oversize/malformed/error frames are drained and discarded, with saturating
counters. A partial input can therefore consume time but cannot expose data
or overwrite a committed frame. RX requires at least 60 bytes after FCS removal;
TX accepts shorter application frames for MAC padding.

TX backpressures before accepting a frame if all slots are occupied. Once a
frame starts, it is drained without waiting for output capacity. Complete TX
buffering avoids application-induced MAC underflow. RX cannot backpressure
the MAC: if full at the start of a frame, it discards the entire frame, even
if a slot becomes available before its final beat. Both retain output data,
keep, last and valid under downstream backpressure. RAM readout is synchronous,
with one beat per cycle available inside a committed frame.

## Cancellation and status

Synchronous flush cancels all queued frames and drains a partial input to its
old last boundary. If any prefix of the current output frame was already
consumed, `m_abort` is asserted independently of ready. The consumer must
abandon that partial frame. An input source that survives a lane flush must
finish/drain its old frame boundary before submitting a new frame; a shared
reset resets both sides instead. Arbitrarily treating an old tail as a new
frame is not allowed. A source that never ends a frame needs a higher-level
session timeout/reset; the queue does not fabricate last or recover framing.

The lane wrapper flushes queues and resets its MAC on disable/link loss. It
withholds application TX ready while inactive, exports `tx_flush`, and routes
RX abort to the application. It leaves unrelated board services outside its
reset scope. Physical transceiver reset and TX permission are external board
control responsibilities; this module does not autonomously arm a PHY.

Counters saturate at 32 bits. Good means committed to the queue, not sent on
the wire or acknowledged by another machine. Dropped counts invalid input
frames at their final beat and committed frames invalidated by flush. Bad,
overflow and flushed counters describe causes and may overlap. A partially
discarded input is counted when its boundary arrives. Wrapper counters also
count MAC bad-FCS and unexpected TX-underflow pulses. Application session identity and individual packet completions remain future
work. Coherent host-readable bank/test snapshots are implemented by the
experimental packet service; generic stream clients need their own completion
and ownership policy.

## Multi-lane composition and fault isolation

`ethernet_packet_bank` composes up to eight lane wrappers with
`ethernet_lane_guard`, independent clock observers and coherent health
snapshots. It has no physical pins or host register window. Every application
stream and `traffic_allowed` belongs to its corresponding `lane_clk`; there
is no implicit application clock crossing. The bank does not depend on DDR.

An external reviewed board policy supplies each lane's `permission_async`,
including the applicable host/session, thermal and transmit-lease inhibits;
`phy_ready_async` must represent the required TX/RX reset/calibration readiness.
Permission is not a PHY reset output and must not depend on receive block
lock: the physical transmitter needs to send IDLEs during acquisition.
The bank independently waits for a live fabric clock, synchronized permission
and readiness, and 64 consecutive lane-clock block-lock samples by default.
A missing block-lock sample restarts qualification. This is admission policy,
not the vendor PCS block-lock algorithm or high-BER qualification.

Permission, PHY readiness or clock-watchdog loss asynchronously inhibits packet
admission, even if the lane clock stops. Release takes two lane-clock
synchronizer stages and fresh block-lock qualification. The inhibit remains
effective after a short revoke/restore while the clock is stopped. Common reset
also asserts asynchronously and releases through two lane-clock stages.
Link faults flush packet queues and reset only that lane's MAC; they do not
clear its health counters, reset other lanes or reset PCIe/DDR/telemetry.
Existing partial TX tail-drain and RX abort rules above still apply. A MAC
reset can eliminate an unfinished RX input tail, so conservative fencing can
also discard the first subsequent frame through its last boundary.

`capture` and all `capture_*`, `snapshot`, `clock_live`, `clock_age`,
`clock_edges` and `clock_sequence` ports belong to the independent monitor
clock. Each lane has its own one-outstanding capture handshake. A stopped lane
times out with invalid, zero snapshot data while other lanes remain queryable.
The timed-out request stays busy until its late acknowledgement is discarded;
it cannot label that late data as a new capture. A previous successful capture
is historical until another request; clients must use clock age and their own
capture age, not treat `capture_valid` alone as current link health.

Each lane's 352-bit snapshot comprises eleven little-endian 32-bit words:

| Word | Contents |
| --- | --- |
| 0 | Bit 0 packet admission, bit 1 sampled PCS block lock, bit 2 synchronized permission/readiness; other bits zero |
| 1 | TX frames committed to queue |
| 2 | TX dropped frames |
| 3 | RX frames committed to queue |
| 4 | RX dropped frames |
| 5 | RX bad frames |
| 6 | RX overflow frames |
| 7 | MAC bad-FCS events |
| 8 | MAC TX-underflow events |
| 9 | Observed packet-admission up transitions |
| 10 | Observed packet-admission down transitions |

All counters saturate at 32 bits and clear on common reset. Admission events
count lane-clock observations; they cannot count every monitor-domain fault
while the lane clock is absent. Snapshot words are captured together in that
lane; captures across lanes are not simultaneous, and clock-observer outputs
are separate monitor-domain observations. Common reset and the existing
snapshot held-bundle timing contract must be preserved in whole-card integration.
This is the stream source interface; its experimental PCIe register mapping
is described separately in the packet ABI.

## Verification and remaining acceptance

`make packet-frame-queue-sim` runs Icarus and Verilator without external IP.
Tests cover withheld tails, output stability under stalls, ordering, malformed
keep, early/final errors, configured minimum length, oversize, full RX drop,
full TX backpressure, simultaneous final-pop/commit, pointer wrap, queued and
partial flush, output abort, tail fencing and reset/recovery.

`make ethernet-packet-sim` requires the pinned external MIT MAC source recorded
in `hardware/ethernet/ip/mac_sources.json`. Exact file hashes are checked before
compilation; no downloads or third-party scripts are run. Both simulators cover
six frame lengths, application TX gaps without MAC underflow, corrupt wire FCS
rejection, RX queue overflow with recovery, and link-down flush/recovery. The
simulation connects XGMII directly, so it is not PCS or serial-card evidence.
Legacy MAC width/PTP-disabled/incomplete-state-case warnings are retained;
owned code warnings are not hidden. Upstream warnings still require production
review, including state recovery from invalid encodings.

`make ethernet-lane-guard-sim` tests admission qualification, asynchronous
revocation with a stopped clock, restart, PHY/watchdog faults and event/reset
semantics in both simulators; it is included in ordinary `make check`.
`make ethernet-packet-bank-sim` additionally requires the pinned MAC sources
and composes all eight lanes with unrelated clocks, packet scoreboards,
coherent counter captures, partial-TX fencing, RX abort, stopped-clock timeout,
late-ack discard, recovery and lane isolation. It uses direct per-lane XGMII
loopback, not the hard PCS or serial DAC.

`python3 scripts/check-qsfp-baser-generated.py GENERATED_DIRECTORY` checks
actual generated parameters/ports and runs tagged data/control/reset/clock
wiring tests in both simulators. Its vendor-body stub cannot establish coding,
CDR, FIFO or reset behavior. The current experimental whole-card service adds
versioned packet capabilities, health publication and board reset/permission
integration. A new target still needs its own clock/CDC constraints and exact-
image review before loading; it does not inherit another image's qualification.
