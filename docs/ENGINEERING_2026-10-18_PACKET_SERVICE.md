# Packet-service integration — 2026-10-18

Active implementation/validation record. No packet-mode hardware result yet.
The current known ABI07 hardware baseline has not been changed by this work.
Interface: [packet ABI](QSFP_PACKET_ABI.md).

## Completed source and simulation work

- Added board-facing packet service around the eight-lane packet bank, generated
  hard BASE-R frontend and existing finite TX permission policy. Added bounded
  same-card frame clients, coherent packet/test capture publication and explicit
  accepted-start token reporting. No new board control pins or storage accesses.
- Added optional control ABI0.11 discovery, separate packet component/recipe,
  capability decoder support and temperature coexistence. Default/raw designs
  retain their existing interfaces. Qsys fixtures reject incompatible mode
  combinations before modifying the input project.
- `build/ethernet-frame-selftest.GSPfBV/`: Icarus and Verilator pass, with
  independent Python checks of emitted Ethernet frame bytes/lengths. The first
  simulator composition needed TX/RX combinational blocks split to avoid an
  artificial dependency loop. A testbench width warning and golden-check keep
  mask were corrected; final owned warnings are not suppressed.
- `build/qsfp-packet-service.rfFAm4/`: Icarus and Verilator pass eight-lane
  MAC/service composition, capture/token checks, bounded clean batches, isolated
  lane0 lock loss, host loss and restart. Frozen simulation inputs still match
  maintained files. The initial run's restart command was issued before host-
  presence synchronization completed; the bench now respects that boundary.
- Six host protocol fixture groups pass, plus nine Qsys topology/refusal groups,
  packet/temperature directory fixtures and three clock-plan fixture groups.
  CLI defaults to a plan and cannot access hardware. Its transport API requires
  a separately owned ordered interface; no new direct PCIe transport is active.

## Generation and current composed build

Maintained BASE-R generation recipe exposes64-bit XGMII data/control, uses
40-bit PCS/PMA and the required RX clock-compensation FIFO/threshold7.
The first standalone wrapper mistakenly called a nonexistent checker after
successful generation. Correcting that name and validating the saved output
passed the143-port contract and paired packing tests at
`build/qsfp-baser-contract-1ey_k3g8/`.

The first composite generation `build/catapult-diag.wudXNw/` stopped at catalog
registration because its restricted Tcl interpreter lacks `file normalize`.
The component metadata is now declarative and the build entry point verifies
the pinned external MIT MAC subset before catalog generation. The corrected
catalog retry succeeded. No failed-generation image was built or loaded.

## First composed fit and clock review — 2026-10-19

**CONFIRMED from saved compiler reports, not hardware:**
`build/catapult-diag.4gMLa0/` completed map, strict selector preflights,
clock planning, fit, assembler and STA. It uses41,463 ALMs (24%),60,203
registers,324 RAM blocks (16%) and one DSP;203 package pins are assigned.
The SOF SHA256 is
`02771bd623b58b42fba087d56b8733fb370b5580129253ad32209ab41febe33b`.
**Rejected for loading:** four-corner minimum setup -6.540 ns and recovery
-6.126 ns (hold +0.030 ns, removal +0.101 ns). No packet SOF was loaded.
Detailed paths and coverage are in its `coverage-review/` directory.
Rejected-fit checkpoint (internal record, not published);
338 source/image/report files were archived and rehashed at
`<archive>`.

The961-input conservative manifest matched before fixes.300 exact owned inputs
were then preserved in `owned-inputs-before-fix/`; the original manifest now
correctly differs from maintained files. Implicit vendor dependencies are not
claimed completely covered. Build uses eight workers.

Path review found two concrete integration defects: raw monitor-domain inhibit
bypassed the lane run synchronizer and reached packet datapaths, and packet
reset constraints selected `boot_reset_done` instead of actual `native_release`.
The lane gate now uses its asynchronously cleared, synchronously released run
stage; constraints target the actual board reset and monitor-to-run entries.
Stopped-clock shutdown and recovery still pass both simulators at
`build/ethernet-lane-guard.WIygI8/`. Eight-lane composed simulation with that
inhibit fix passes both simulators at `build/qsfp-packet-service.LE5zVu/`; its
frozen sources predate the subsequent PLL integration. The new PLL-loss fixture
at `build/qsfp-packet-service.JqlOg2/` passes Icarus, including all-lane TX
revocation and refusal to automatically rearm on regained lock; Verilator
also passes. Offline checkpoint (internal record, not published)
records the rehashed source/log archive. The model is not an analog PLL or serial PCS model.

A separate clock audit exposed a more fundamental error: the generated
`tx_10g_clkout` was approximately257.8 MHz, not the required156.25-MHz XGMII
clock. Rebuild `build/catapult-diag.sq0G9A/` was deliberately stopped before
map to avoid compiling that known-wrong clock feedback again. Vendor
UG-01080 (2020.06.02), Figure3-10, specifies a reference-derived fPLL clock
and0-ppm relative TX frequency error. The unmodified vendor PDF, extracted
text, URL and SHA256 are preserved under
`<corpus>/docs/packet-clock-review-20261019/`.

Current correction generates one integer-N fabric PLL:644.53125 MHz ->
156.25 MHz (8/33), shared by all eight XGMII lanes through a global clock.
The eight independent *raw RX* regional clocks remain a requirement only of
raw-PMA designs. Packet preflight/planning checks now expect the shared global
clock. Fabric PLL lock participates in TX eligibility. Generation and147-port tagged wiring now pass both simulators at
`build/qsfp-baser-contract-_txo57ag/`; the emitted PLL parameters match both
frequencies and integer-N mode. This does not establish physical clock behavior.
Fresh frozen build: `build/catapult-packet-clockfix-9kbftmso/`; generation and synthesis completed with0 errors (302 warnings,16m21s).
The strict preflight rejected its reported fabric period. A precise-reference
retry established that TimeQuest itself truncates even1.551515152 ns to1.551 ns
(warning114001), and reports the derived clock as6.397 ns. Thus the earlier
rounding explanation alone was incomplete. The maintained generator retains
the precise nominal reference; it does not change the physical PLL parameters. Fresh constraint-only fork
`build/catapult-packet-precise-_v70h8ir/` reuses the unchanged mapped design,
with1,959 copied database-file hashes, parent manifest identity and the exact
SDC/QSF-only delta recorded in `synthesis-provenance.json`. Its1,064-input
pre-fit manifest was captured before resumed preflight/fit; no RTL, pins or IP
parameters changed between these two builds. Its first preflight rejection is
preserved in `preflight-v1/`. The resumed1,066-input manifest adds two frozen
review tools before any fitter stage: they check the33/8 period ratio against
the quantized reference with one further picosecond of output resolution, plus
the nominal reference bound. Fixtures reject wrong dividers, wrong references
and invalid values. The clock report explicitly distinguishes nominal6.4 ns
from the STA value; this is not a claim that the physical PLL runs faster.
The packet and temperature preflights subsequently pass. Physical planning
also passes, allocating one packet GCLK13 with15,008 fanout; full fitting is
running. The emitted integer-N frequencies and derived16/33 then/2 clock chain agree
with the intended ratio. Fitted counter settings and live clock observation
remain required. No tolerance was added to mask a data-path timing failure. Actual fitted clock frequency, pin
legality, fresh fit/timing and hardware remain unverified.

Vendor interface review also checks UG-01080 Table13-44: the packed
`rx_10g_control[9]` block-lock indication is synchronous to `rx_10g_coreclkin`
when the RX FIFO is used. It is distinct from the separate raw block-lock
status port. The generated RX clock-compensation and TX phase-compensation
FIFO modes match that boundary. Thus the selected packed block-lock bit is a
lane-clock input to admission; no additional asynchronous status path is
inferred merely from the separately named PHY output.

A separate ABI11 ordered C transport now passes host-RAM allowlist/identity/
no-mutation checks along with the six protocol groups (eight groups total).
It does not open hardware or perform DMA; live qualification is still pending.
The prepared trial at `build/packet-first-trial-poa_lw6v/` has an exact rollback
copy, a NOT_ELIGIBLE gate and frozen host inputs. Default-plan, unreviewed-image
refusal and actual C/Python protocol composition against anonymous host RAM
pass. Planned operations are receive-only fabric-clock observation and two
finite packet batches, followed by verified ABI07 rollback; none has executed.

Full host-only job `fpga-mcp-job-ov20gq07` failed on a testbench parameter-width
warning; the corrected affected platform-control suite passes at
`build/platform-control.1XJqCT/`. Full rerun `fpga-mcp-job-hj8ua33s` passed with exit0, but it began before the
later clock/transport changes and cannot establish their acceptance. Full validation `fpga-mcp-job-jacobanl` also passed with exit0, including all
eight protocol/C-transport groups. A subsequent reference-clock precision-only
build-script correction passes shell syntax and three build-input fixtures;
full validation `fpga-mcp-job-vol6gv63` passed with exit0 after that edit.
The subsequent quantization-aware clock-check fixtures pass; full validation `fpga-mcp-job-lvuep1zy` passed with exit0. The final strict
header/health-directory and bank-counter checks pass nine protocol/C-transport
groups, and full host-only `fpga-mcp-job-vvf7a1fu` passes with exit0.
The Quartus Tcl bridge remains disconnected; local tools and bounded MCP jobs
work without reconfiguring it.

## Required before any packet trial

Finish full host checks, synthesis, strict post-map selector/clock-cell preflight,
clock planning, fitting, four-corner timing, pin/CDC/coverage/bundle review and
exact input/image preservation. New packet constraints do not inherit raw-PMA
clock selectors. Timing and analog/PHY behavior remain unverified by simulation.
Then separately review a finite volatile-load/DAC test and known ABI07 rollback,
with host/Adaptec coexistence and no DMA or persistent programming. This record
must be updated with the actual result, including failed checks and any skips.


## 2026-10-19 routed review and first physical packet trial

**CONFIRMED build evidence:** `build/catapult-packet-precise-_v70h8ir/`
finished fit, assembly and STA. Exact SOF SHA256:
`2fc670b37a0e1ce6ad7f884da26de3608c1edba54feeda8e50608b114fff91e1`.
All1,066 frozen compiler inputs match;203 routed pin assignments agree.
41,528 ALMs (24%),60,653 registers,324 RAM blocks (16%),4,823,736 RAM bits,
one DSP,21 PLLs. Four-corner minima:setup+.153 ns, hold+.021 ns,
recovery+.604 ns, removal+.076 ns, pulse width+.094 ns. Fitted fabric PLL
M32/N66/C2 gives exactly8/33 of644.53125 MHz; GCLK13 carries packet clocks,
GCLK1 temperature. Four-corner raw mailbox maxima:packet3.081 ns,
test3.227 ns, temperature1.336 ns, all below24 ns. No unclassified owned
no-clock/multiple/generated entries remain. Vendor HIP/EMIF/JTAG coverage
remains incomplete;8 additional undelayed PHY outputs are unconnected vendor
`asynchdatain` outputs, not active application signals. This is bounded lab
eligibility, not production signoff. Candidate/review archive:
`<archive>`.

The first volatile attempt (`build/packet-first-trial-poa_lw6v/`) loaded and
enumerated Gen2 x1 but failed before RX/TX:the frozen host package lacked the
transitive `temperature-status.py` dependency. Automatic ABI07 rollback passed.
The corrected package's actual C transport/helper/protocol/decoder operations
were exercised on a fake PCI hierarchy and host RAM before retry.

**CONFIRMED on our card:** retry `build/packet-trial-hostfix-kk57xuv0/`
loaded the same SOF at Gen2 x1, ABI11. Enumeration temperature was valid29 C.
DDR startup reached READY. RX-only observation returned163,841 divided edges
on every lane per16,777,216 board-clock cycles:156,250,953.674 Hz relative to
nominal board125 MHz, consistent with156.25 MHz and one-edge quantization.
No TX was armed during that observation.

The first packet batch passed all eight TXn->RX(n XOR4) DAC paths,16 frames
per lane (128 total), cycling64/128/512/1518 bytes excluding FCS. Each client
reported sent16/received16/bad0/aborts0 with fresh accepted token; bank FCS,
malformed/drop/overflow/underflow counters were zero. This is physical
Ethernet-frame integrity evidence, not sustained application throughput.

The second batch timed out waiting for active/pending to clear after accepted
start. The log contains no fresh failure snapshot; root cause is **UNKNOWN**.
Do not treat repeat/rearm as passed. Next collect bounded pre-STOP failure
state, then correct the demonstrated fault. Both attempts restored ABI07 READY;
latest scan excluded3 pages with1,048,573 usable, fresh allocation ID0, command0,
root policy auto, Adaptec/mount intact. No DMA or flash/EEPROM writes occurred.
193 trial files were copied and hash-verified to
`<archive>`.
Checkpoint (internal record, not published).

Independent whole-card work remains production DMA lifetime/recovery, DDR
retirement acceptance and boot/settings ownership; packet progress does not
supersede those requirements.


## 2026-10-19 fresh failure capture and missed-start correction

The host now captures bounded pre-STOP diagnostics on a batch protocol deadline:
control/active/pending/token state plus fresh coherent packet/test mailboxes,
with50 ms additional diagnostic budget, no lease renewal and no extra ARM/TEST.
Eleven protocol/C tests pass, including stale/stalled capture and transport
failure cleanup. A frozen actual-helper/RAM composition also passes. Full
host validation `fpga-mcp-job-nylfck_1` is running; do not claim its result yet.

**CONFIRMED:** trial `build/packet-trial-diagnostics-67xups1_/` loaded the same
reviewed SOF and failed its first batch, proving this is intermittent startup,
not exclusively second-batch failure. The fresh snapshot had armed/eligible/
admitted masksff, no policy faults or rejected test commands, token1, no pending
acks and only lane2 active. Seven lanes acknowledged token1 with **start
accepted=0** and submitted0. Lane2 submitted16; lane6 received16, with zero
packet-error counters. The remaining lanes received0. This localizes the
failure to client start admission rather than evidence of corrupted DAC data.

**INFERRED from source and reproduced in simulation:** `request_sync2` was acknowledged unconditionally;
the separately synchronized `test_gate2` could arrive later, causing the one-
cycle start opportunity to disappear. The corrected receiver retains the
request until permission/admission and client-idle are true, then starts and
acknowledges on the same lane edge. If unavailable for16 lane-clock edges, it
acknowledges rejection without starting, so cancellation cannot leave a running-
clock request pending forever. Stopped clocks still require restoration before
that handshake can finish. Token acceptance must remain explicitly checked.

The regression deliberately holds lane0's gate low across request arrival.
The **old RTL fails** with `acknowledged before session permission` at1.1424 us
(`build/qsfp-packet-service.gZPbrN/regression-pre-fix.log`); corrected RTL passes
this case in Icarus. The frontend model now runs a separate156.25-MHz clock,
stops it on PLL reset, and explicitly asserts common reset while it is stopped.
A normal STOP/restart second batch also passes. Final paired validation adds
bounded rejection when permission stays unavailable; its result is pending.
These simulations do not establish the corrected image's physical behavior.

Automatic rollback verified ABI07 READY,2 bad pages/1,048,574 usable, command0,
fresh allocationID0, original root policy and Adaptec/mount intact. Kernel delta
contains expected enumeration/BAR messages, no new AER/RAID fault.129 files
were copied and hash-verified to
`<archive>`.
Failure checkpoint (internal record, not published).

Fresh source-frozen corrected build:
`build/catapult-packet-startfix-zs9l727f/`. It regenerates all IP and recompiles;
no hardware action is part of that runner. Full pin/timing/coverage/hash review
and a separate bounded load/rollback review remain required before loading.


Validation note: full host job `fpga-mcp-job-nylfck_1` failed because Verilator
aborted with `double free or corruption (fasttop)` while compiling the unchanged
packet queue test. The same queue test immediately passed both simulators in
`build/packet-frame-queue.NSj4HO/` without source edits. Cause of the compiler
abort is unknown; it is not a passing full-suite result. A full rerun is required.
A superseded eight-lane Verilator compile (`UWPMph`) also died with signal9
while overlapping a duplicate large compile. The obsolete `gZPbrN` compile was
terminated explicitly; its successful Icarus and old-RTL rejection evidence
remain preserved. Final paired run `M8hE79` is still running separately.


Final corrected service run `build/qsfp-packet-service.M8hE79/` passes **both
Icarus and Verilator**, including delayed session permission,16-edge bounded
rejection, two batches separated by STOP/clock halt, fabric-PLL loss, explicit
rearm, host loss, lane isolation and restart. No owned-source Verilator warning
was accepted. The actual generated Qsys compiler copy is byte-identical to the
maintained and frozen corrected RTL (SHA256
`d7f0611c648faec522ded810922646ac22d15b77021ebeedbb360d6fa185c83a`).
The host now also tests fresh acknowledgement without acceptance;12 groups
pass. Full host rerun `fpga-mcp-job-71g91rll` is running. Corrected image remains
unverified physically; Quartus synthesis is still running. Preserved paired
sources/logs, old-RTL rejection and host sources:
`<archive>`.
Source checkpoint (internal record, not published).


Full host-only rerun `fpga-mcp-job-71g91rll` completed with **exit0**, including
all12 packet protocol/transport groups, independent frame-byte checks and the
portable RTL suites. This resolves validation status, not the unknown cause
of the preceding compiler abort. New Quartus build remains in synthesis.
Prepared16-batch trial `build/packet-startfix-trial-r86d14t1/` passes default-
plan, syntax and actual frozen-helper/fake-PCI/RAM fixtures, but its review is
explicitly `NOT_ELIGIBLE` until a new exact SOF and routed reports are reviewed.


Corrected build synthesis passed (0 errors,302 warnings,14m08s); strict packet
preflight also passed. MCP verifies all1,067 recorded inputs with no mismatch;
no new SOF exists yet. Temperature preflight, planning, routing and timing follow.


Temperature preflight and placement planning also pass (planning0 errors,
6 warnings). Clock-plan review finds one packet GCLK13 with15,032 fanout.
Full routing is running; that planning result is not timing/frequency signoff.


Corrected fit and assembly passed:fit0 errors/35 warnings,21m43s,61m CPU.
Final resources41,531 ALMs (24%),60,590 registers,324 RAM blocks (16%),
4,823,736 block RAM bits (12%), one DSP and21 PLLs. All203 routed pins match.
Fitted PLL remains integer-N/dedicated input,644.53125 MHz,M32/N66/C2,
exact8/33 ratio to156.25 MHz. Packet GCLK13 fanout14,537; ADC GCLK1 fanout278.
Routed average/peak interconnect use8%/28%. Assembly SOF SHA256:
`3a6802a0a2278b2a31d1c0a5aed851fbd89cd44316673118d760eaa415996834`.
A hash-checked copy is staged in the prepared16-batch trial, still explicitly
`NOT_ELIGIBLE`. Standalone timing/coverage/bundle and final input review remain.


Final corrected-image review passed:all ten build stages exit0;1,067 compiler
inputs and the single SOF hash verify. Four-corner minima setup+.078 ns,
hold+.019 ns, recovery+.418 ns, removal+.068 ns; pulse width+.094 ns. Raw
mailbox maxima packet3.022 ns, test1.909 ns, temperature1.350 ns versus24 ns.
Coverage ownership buckets and all undelayed I/O rows match the earlier review;
initial list-order comparison rejected reordered rows, then full sorted rows
matched exactly. No unclassified owned entries. STA warning codes/counts match
the previous image. Postfit clock query confirms32/66 then/2, quantized6.397 ns,
nominal6.400 ns and the strict constraint sentinel. Existing vendor coverage
limits remain; this is bounded lab eligibility, not production signoff.

1,181 files (all compiler inputs, image/reports/review and frozen trial package)
were copied and hash-verified to
`<archive>`.
Candidate checkpoint (internal record, not published).
The separately reviewed16-batch trial now runs at
`build/packet-startfix-trial-r86d14t1/`; physical result and automatic rollback
are pending. No hardware programming is part of the build/check pipeline.


## Corrected-image first physical trial:13 passes, then verification failure

**CONFIRMED:** `build/packet-startfix-trial-r86d14t1/` loaded corrected SOF
`3a6802...96834`, negotiated Gen2 x1 and reached DDR READY. Thirteen consecutive
batches passed all eight paths:1,664 frames, correct bytes/tokens/FCS and zero
bank-error counters. Batch13 had208 MAC TX/RX frames per lane cumulatively,
all clients16/16/0/0 with accepted fresh token; temperature31 C.

Batch14 completed but failed result verification. Its fresh result existed
inside the protocol function, but the generic ValueError discarded it and the
helper saved only timeout diagnostics. Exact failing lane/counter and cause
are **UNKNOWN**; do not claim16-batch qualification. The test aborted on that
first failure. Automatic rollback restored ABI07 READY,2 bad pages/1,048,574
usable, allocationID0, command0, original root policy and Adaptec/mount intact.
142 files were copied/hash-verified to
`<archive>`.
Physical checkpoint (internal record, not published).

The maintained host protocol now raises `PacketVerificationError` carrying the
already-fresh failing snapshot. No recapture overwrites that evidence, no new
hardware commands are added, and acceptance is unchanged.13 host groups pass.
The guarded helper saves partial operation/error data for every operation
failure and saves typed diagnostics, including verification failures. Its
actual frozen C/Python/helper/fake-PCI/RAM fixture exercises both success and
failed-verification cleanup, including command2->0 and final STOP; both pass.
Full host rerun `fpga-mcp-job-1zpc0nvn` is running. The prepared same-SOF retry
at `build/packet-verification-trial-mmk4d14v/` permits up to64 finite batches
(8192 frames), aborts on first failure, and is still `NOT_ELIGIBLE` pending host
review. There is no new FPGA synthesis or persistent programming for this
reporting-only refinement. Independent production DMA/DDR-retirement/boot work
remains in the acceptance matrix; repeated clean batches do not erase the
unexplained verification failure.


Host rerun `fpga-mcp-job-1zpc0nvn` passes with exit0, including13 packet groups.
The frozen actual-helper fixture also checks a retained PHY policy fault after
otherwise passing frames:it saves partial/fault data, raises failure and restores
PCI command0. No test diagnostic file is left in the live result location.
25 package/source files were archived and hash-verified at
`<archive>`.
Same-SOF64-batch retry is separately reviewed and now running; it stops at first
failure and restores exact ABI07. Physical result/restoration are pending.


## Same-image diagnostic retry identifies one RX drop

**CONFIRMED:** `build/packet-verification-trial-mmk4d14v/` stopped at batch9
after8 clean batches. All nine batches' clients sent/received16 correct frames
per lane, with accepted token, bad0/aborts0. The fresh failing snapshot shows
lane7 packet words `[7,144,0,144,1,0,0,0,0,9,8]`:RX dropped_frames1; no bad,
overflow, FCS or TX-underflow events. Every other lane has zero error counters.
This is1,152 checked payload frames including the failing batch, not a clean
64-batch qualification. Retained-counter acceptance correctly failed.

**INFERRED from queue source:** a flush-invalidated committed frame or retained
input fence can increment dropped without bad/overflow. The exact phase and
mechanism remain **UNVERIFIED**. Do not label it corrupted payload or silently
ignore the counter. `packet_frame_queue` deliberately retains an unfinished
input boundary across flush; the RX wrapper also resets its upstream MAC.
The already-documented conservative first-frame fencing behavior and lifecycle
counter semantics need observation before any RTL change.

Rollback again verified ABI07 READY,2 excluded pages/1,048,574 usable, command0,
root policy and Adaptec/mount intact.141 files were copied and hash-verified:
`<archive>`.
Captured fault checkpoint (internal record, not published).

The host protocol now optionally observes three phases:after RX startup before
ARM, after admission before TEST, and normal final results. Added SNAPs are
read-only at board level and labeled measurement-only; they add delay and do
not clear counters or weaken final acceptance.16 unit groups pass, including
phase localization of an injected retained drop, timeout evidence retention
and primary verification data surviving a failed STOP. The actual frozen
helper/C/Python/fake-PCI/RAM fixture also passes with lifecycle observations,
negative verification and retained PHY-fault paths. Full host job
`fpga-mcp-job-_xp94xi7` is running. Same-SOF lifecycle trial prepared at
`build/packet-lifecycle-trial-sw50sfy1/`, still `NOT_ELIGIBLE` pending host review.
Source stream docs now reflect the measured reference-derived clock and
experimental host snapshots; the RX fencing limitation remains explicit.


Full host job `fpga-mcp-job-_xp94xi7` passes with exit0, including16 protocol/
transport groups. Actual frozen helper verifies the optional lifecycle stages
with TX-off/admitted policy states, as well as negative verification and policy-
fault reporting/cleanup.25 files were archived/hash-verified to
`<archive>`.
The separately reviewed same-SOF64-batch lifecycle trial is now running at
`build/packet-lifecycle-trial-sw50sfy1/`; physical result/restoration are pending.
Observation delay is explicit:passing this profile alone does not qualify the
earlier immediate-start profile.

## Lifecycle result and workload interval classification — 2026-10-19

**CONFIRMED:** the lifecycle trial completed33 strict batches and stopped at34
for lane7 RX-drop1. That counter was already1 after RX startup with TX unarmed,
and unchanged before/after TEST. All34 active intervals have exact16-frame
TX/RX deltas on all8 lanes,4352 payload frames total, zero new errors or
admission changes, fresh accepted results and ready/lock/permission at both
boundaries. This localizes the event between sessions; precise STOP/restart
mechanism remains **UNVERIFIED**. Exact ABI07 rollback passed READY with4
excluded pages,1048572 usable, command0, root policy and Adaptec/mount intact.
167 evidence files were archived and hash-verified at
`<archive>`.
See `checkpoints/2026-10-19-packet-lifecycle-dac.json`.

The host now offers explicit `counter_scope='active_interval'` and pure
`verify_interval`, with default strict retained acceptance unchanged. Counters,
prior errors and the retained verdict remain visible. New/reset/saturated/stale
evidence fails closed.20 host groups pass, including the real failing retained
pair; all34 actual pairs pass offline interval replay. Newly selected runtime
API mode has not been executed live. No additional FPGA programming was needed.

**CONFIRMED host-memory incident:** kernel records identify global OOM victim
Verilator PID20451 (21920508 KiB virtual,11071484 KiB anonymous resident at
kill). Multiple elaborations overlapped; another obsolete run was stopped,
and final `build/qsfp-packet-service.M8hE79/` passed both simulators. Optional
large MAC simulations now use a shared cross-checkout process lock while
retaining eight C++ workers per run. Real-process exclusion/release tests pass.
The separate earlier `double free or corruption` abort remains unexplained.

Independent whole-card work: generation-only composition of DDR DMA, packet
service and temperature succeeds at
`build/catapult-all-services-probe-j37tdh19/`; no fit or hardware action.
Generated native width/routes and combined host admission still need review.

Generated route review now passes: both DMA masters reach only HIP Txs at0
and the4-KiB owned-DDR target at0x200000. Packet0x1000 and temperature0x2000
remain separate BAR0 targets, unreachable from those DMA masters. Platform
parameters advertise all three services. Paired Icarus/Verilator simulation of
the actual generated DMA confirms16-byte native beats and16/64/2032-byte
transactions; the old8-byte profile reproduces the32-of64-byte stall.
Evidence: `build/generated-dma-width.pOzJXB/` and probe
`integration-review.json`. This remains a generation/simulation result; host
capability admission, response CDC routing margin and combined fit/physical
qualification remain open. OOM kernel evidence, guard source, generated-route
review and maintained-verifier replay of all34 physical snapshot pairs are
archived/hash-verified (11 files) at
`<archive>`.

Full host-only validation `fpga-mcp-job-6qm6oyv1` passes with exit0, including
the new cross-checkout simulation-lock regression and20 packet host groups.
No hardware actions; `git diff --check` also passes.
