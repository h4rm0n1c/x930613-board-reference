# Combined platform: DMA discovery and response margin

The next whole-card image combines Gen2 PCIe1, the allocator-owned DDR DMA
target, eight packet lanes and on-die temperature. This record concerns source,
host validation and build preparation. No hardware load or persistent write.
The last verified live image remains the ABI07 rollback in [STATUS](../VALIDATION.md).

## Changes

- PCIe capability interface0.2 declares the read-only header DMA profile.
  Native width is extracted from initial generated ports and checked against
  final regenerated ports before fitting. Global ABI and other capabilities
  remain unchanged. Unknown/mismatched profiles fail admission.
- The lab VFIO helper supports an explicitly compiled16-KiB combined profile,
  requiring compatible discovery before publishing IOVAs or enabling BME.
  `platform-ddr-combined-tool128` only compiles host software. The lab wrapper
  explicitly checks the selected aperture. Subsequent host-only work extends
  the guarded workflow as recorded below.
- The DDR response toggle gets a third synchronizer stage. Capture moves one
  real source cycle later, providing at least12 ns settling at250 MHz. SDC
  retains exact bundle ownership, setup multicycle3 and an8-ns route limit.
  The old6-ns routing goal is not relaxed without a protocol change.

The full contract and limits are in [DMA_TRANSPORT_PROFILE](DMA_TRANSPORT_PROFILE.md).
Production queues/interrupts, session/free semantics, runtime retirement and
boot/management work remain cumulative requirements.

## Focused evidence

**CONFIRMED host/simulation:**

- Two generated-profile test groups pass, including inconsistent port widths,
  supported8/16-byte widths, combined Qsys parameters and final-width mismatch
  refusal. Twelve C/wrapper harness groups pass, including the16-KiB profile
  and corrupted/mismatched discovery; all C variants compile with warnings as
  errors. Eighteen existing DMA workflow fixture groups pass.
- `build/platform-control.Q6faTK/` passes paired control/decoder tests, both
  native profile widths, read-only fields, absent-DMA suppression, packet/native/
  diagnostic discovery and temperature coexistence. Early focused runs stopped
  on Verilator parameter-width warnings; explicit one-bit CLI values and the
  typed testbench parameter fix these without suppressing warnings.
- `build/ddr-dma-cdc-margin.oXnTbf/` passes paired minimum-delay/backpressure/
  reset tests. The final additional settling-stage reset case passes Icarus at
  `build/ddr-cdc-settling-reset.11ozRM/`; its paired rerun is in full validation.
  Old frozen RTL fails the minimum-time check at
  `build/ddr-margin-regression.6EAVn1/`.
- `build/catapult-combined-profile-1k0cfqul/` completes combined generation and
  final-profile consistency checks:16-byte native beats,2032-byte chunks,
  native bit11,1-MiB diagnostic host aperture. Its actual regenerated core
  passes Icarus and Verilator at `build/generated-dma-width.Bn6Fm7/`; the old
  8-byte mode reproduces the32-of64-byte stall. This probe predates the final
  test-parameter cleanup; use the separate final candidate for compilation.

First full validation `fpga-mcp-job-q9pv5aq2` stopped early: an old QSFP fake
BAR labeled every capability interface0.2, including PCIe, without any profile.
Correcting only its PCIe record to the actual legacy interface0.1 resolves the
four decoder errors. The affected8 transport tests and native/temperature/
workflow fixtures pass. Actual legacy RTL already advertised PCIe0.1; decoder
validation was not weakened. Full rerun `fpga-mcp-job-z__my_6v` passes with
exit0, including the final settling-stage reset case in both simulators.

## Source-frozen candidate and gates

Candidate: `build/catapult-combined-candidate-00m4jo4j/`. Generation freezes
maintained hardware/scripts/tests/Makefile with hashes. Initial `run.py` gates
on the failed first full validation and must refuse compilation. The separate
`run-after-fixture-fix.py` waits for successful generation and that refusal,
preserves the original manifest, applies only the reviewed host-fixture
correction before freezing compiler inputs, then gates on the new full check.
All generation/FPGA inputs remain unchanged by that fixture correction.

The compiler runner rehashes its frozen sources and explicit generated/vendor
inputs, records every stage and rechecks input identity before each stage.
It rebuilds the existing documented HIP shim from unchanged corpus source,
records source/binary hashes and leaves the installed Quartus files untouched.
Eight Quartus workers are configured. Mapping, packet/temperature clock
preflights, clock planning, fit, assembly, STA and coverage/bundle reports are
non-programming stages. Do not overlap the large MAC simulations with fitting.

Even an all-zero stage result leaves `image_eligible=false`: actual pin/clock/
timing/bundle/coverage review and a separately reviewed finite live step are
still required. Next physical acceptance is DDR and packet operation on the
same image, followed by a deliberately composed concurrent workload. Existing
exclusive lab helpers do not establish simultaneous VFIO/packet ownership.

## Host workflow increment during synthesis

The first gate refused compilation after the fixture failure. Successful full
rerun then admitted compilation; the frozen candidate is now in mapping with
no hardware actions. Its frozen sources retain the earlier host workflow;
the following source changes are a separately identified host-only increment
and do not change the fitted-image source manifest.

`run-pcie-ddr-workflow.py` now accepts an explicit16-KiB combined profile. It
validates native128 discovery, independently sampled packet magic/revision,
TX unarmed and no active/pending/test-session flags before VFIO binding. It
retains all previous singleton-root/IOMMU checks and failure quarantine. Exact
resource sizes flow through BAR repair, readback and teardown; final snapshots
again require the matching profile and stopped packet session. No packet
command or GPIO/flash/I2C operation is introduced. Exclusive control/reset
ownership remains a caller obligation; this does not establish simultaneous
packet/DMA access.

Twenty-one offline workflow groups pass. New cases reject active or pending
packet sessions and width/limit mismatches, verify refusal before binding with
PM restored, and exercise successful binding/helper-reset/BAR-repair/unbind/
command/override/PM restoration on a fake16-KiB endpoint. Full host job
`fpga-mcp-job-qf2kuvs6` passes with exit0 for this increment. A later
plan/error-message and invalid-aperture guard refinement was directly checked
by the same21 workflow groups; the full suite completed afterward.


## Prepared finite physical acceptance (not eligible)

`build/combined-platform-trial-ncmdr58u/` stages the separately reviewed lab
procedure with no candidate SOF and `NOT_ELIGIBLE` load review. It cannot load
by default.25 staged source/helper/evidence/baseline hashes agree. The real
frozen C/Python/temperature/mmap packet helper passes two batches, lifecycle
captures, failed-verification retention and sticky-policy fault cleanup on
ordinary fake PCI/RAM.12 frozen C/harness and21 frozen workflow groups pass.
The fixture now imports its own frozen test source, closing the previous
scratch-fixture dependency on the live checkout.

The proposed run qualifies startup/temperature/RX fabric clock, then checks
packet pairs around a64-byte round trip, eight full-page isolation and128
full-page integrity iterations. That is8 packet batches/1024 payload frames,
with cumulative faults retained separately from transfer-interval integrity.
These are sequential coexistence tests; no simultaneous packet/DMA claim.

Before invoking any DMA workflow the outer result marks cleanup uncertain.
Only a successful workflow with its final evidence, endpoint unbound and
command0 makes cleanup certain. A hung/quarantined helper has no outer kill or
timeout. If DMA remains uncertain the outer finally path must not remove,
reset or reload the endpoint; retain image/VFIO/root awake for diagnosis.
Normal, proven-clean operation restores the exact ABI07 baseline and checks
RAID coexistence. No flash/EEPROM/I2C writes. Exact fitted-image eligibility and
live preflight remain required; no physical actions occurred in preparation.


Synthesis completes in13m02s with0 errors/300 warnings and61392 registers,
4812030 mapped block-memory bits and1 DSP. These are mapping resources, not
final fitted ALMs. Warning categories/counts match the prior reviewed packet
build except10240 drops15→13; no new latch warning, and two control-window
warnings disappear with the enabled DMA service. Packet clock preflight passes
in58s. Temperature preflight, planning and fitting are still pending. All1073
recorded compiler inputs hash-match.


Temperature preflight, placement planning and clock-resource review also pass.
Full fitting is running. The independent [host address translation audit](
PCIE_HOST_ADDRESS_TRANSLATION.md) supplies source/Icarus evidence for future
high-address Linux DMA; it does not change the current image or diagnostic
profile. Its unresolved Verilator table-model failure is retained explicitly.


Placement succeeds in4m28s and routing completes in3m58s, with estimated
average interconnect9%/peak regional34%. Fitter post-processing and standalone
STA/coverage/bundle reports remain pending; no hardware eligibility inferred.
The offline review checker rejects incomplete corners, nonpositive slack/TNS,
nonfinite or excessive delays, duplicate/missing bundle rows and unrelated
DDR endpoints. Its synthetic self-tests are separately labeled and are not
candidate measurements. Both review scripts wait for all10 successful stages
and unchanged compiler input hashes; their outputs cannot enable a load.


## Seed2 rejected before hardware; bounded retry

All10 tool stages complete with exit0; this does **not** close timing. The
independent checker and bounded MCP both reject slow900mV85C setup−0.105 ns.
The path is generated Avalon limiter `full1`→vendor PCIe completion-buffer
MLAB input, with a4-ns relationship,3.904-ns data delay and−0.101-ns clock skew.
Other corners pass setup/hold/recovery/removal/pulse checks. Raw response delay
is8.686 ns, exceeding the independent8-ns routing goal despite the real12-ns
protocol settling window. Request7.863 ns, packet snapshot2.292 ns, test2.324 ns
and temperature1.518 ns remain within chosen review bounds. Both misses are
preserved; no load occurred. SOF hash:
`b6e10e1cd386da51affb99b309ac63fad79a681348519936ed400391a90bf214`.

All1073 inputs and the SOF verify through bounded MCP. All203 pins match;
fitted packet PLL ratio and distinct packet/ADC global resources pass.
Fit uses43471 ALMs (25%),63750 registers,323 RAM blocks,1 DSP and21 PLLs.
Fit warning code/counts match the preceding reviewed packet image.

Installed TimeQuest25.1 Standard `set_max_delay -long_help` confirms the
exception includes clock latency, and offers no datapath-only switch. Thus
an8-ns exception does not enforce8-ns raw data delay. The maintained emitter
now uses a stricter6-ns clock-relative exception while the independent raw
acceptance stays≤8 ns. Setup multicycle3, hold exemption and the real extra
response stage stay unchanged. Three emitter tests pass; full host rerun
`fpga-mcp-job-km8pfeof` is running. The local help transcript is
`build/set-max-delay-help-script.log`. A separate net-delay help query was
inspected but no new constraint type was introduced.

Fresh retry `build/catapult-combined-seed3-plgmmhwk/` preserves an immutable
430-MiB database snapshot, copies it into an independent project, records all
compiler inputs and reuses the source-identical mapping/clock-preflight results.
It changes only placement seed2→3 and the stricter response exception8→6.
RTL, generated IP, pin assignments and clock definitions remain unchanged.
New planning/clock review, full fit, assembly, STA/coverage and raw-bundle
reports are required; inherited map/preflight results are explicitly labeled.
This is one placement retry, not permission to relax failed acceptance.
The first image remains `REJECTED`; the prepared hardware trial remains
`NOT_ELIGIBLE` and has no candidate SOF staged.

Postfit timing queries identify the request destination as the DDR AFI clock
at200 MHz (5 ns), and the response destination as PCIe coreclkout at250 MHz
(4 ns). The request handshake reaches client capture after at least three
destination periods (15 ns); the added response stage provides at least12 ns.
These protocol windows do not replace the stricter independent raw-delay
review limits of12 ns and8 ns respectively. The seed2 response report illustrates
the distinction:8.686-ns data delay passes the clock-relative8-ns exception
because of positive clock skew, but fails our raw-delay acceptance.

Moving the copied mapping database changes the displayed source annotations
in the planning log to live-checkout paths. The new QSF still references the
frozen inputs. All194 corresponding live hardware files also hash-match their
frozen versions; `reused-database-source-annotations.json` records that check.
The immutable database tar and original mapping input manifest remain the
provenance anchors. No fresh synthesis or changed RTL is claimed for this retry.
The rejected image, compiler inputs and reports are preserved in the
seed2 rejection checkpoint (internal record, not published).

Full host check `fpga-mcp-job-km8pfeof` passes with exit0. An additional
eight-case synthetic-device fixture exercises the actual frozen outer trial:
success and packet failures restore the baseline after proven DMA cleanup;
failed/interrupted workflows, missing/corrupt proof or nonzero final PCI command prevent
reload/removal and retain the awake root. No hardware hooks execute in the
fixture. Source hash and results are in
`build/combined-trial-recovery-review-20261019/result.json`.

The reusable saved-build reader now checks four-corner raw bundle reports as
well as setup/hold/recovery/removal summaries, rejecting stale/incomplete rows,
duplicate corners, inconsistent endpoints, incorrect DDR ownership, nonfinite
delays and exceeded diagnostic route bounds. Native snapshot delays are
reported without inventing a new bound. Thirteen reader fixture groups pass;
the reader rejects both actual seed2 misses. MCP framing/injection tests pass.
Full host rerun `fpga-mcp-job-rmne4l43` passes with exit0 for this tooling change.
Both previously reviewed packet builds also pass the updated reader; the
actual failed combined build reports both its setup and raw-delay misses.
The already-running MCP retains its imported reader until reload; direct CLI
review uses the updated reader. No additional MCP capability was exposed.

An independent read-only TimeQuest experiment applies `set_net_delay -max7.5`
to the exact68-bit response bundle in the rejected fitted database, in memory
only. All four corner queries pass; the slow/hot report measures8.686 ns with
−1.186-ns net slack, reproducing the raw path independently of setup clock
skew. Other corners measure7.726/6.157/5.769 ns. This establishes the report's
applicability to the whole response path; its effect on fitter optimization is
still **UNVERIFIED**. No project/settings file or active seed3 input changed.
Script, primary tool help, reports and hashes:
`build/ddr-response-net-delay-query-20261019/`. This supplies a concrete next
constraint investigation if seed3 fails; it does not relax the8-ns acceptance.

## Seed3 rejected; register the actual host backpressure boundary

All10 stages complete with exit0. The response now meets the raw bound at
7.177 ns; request8.324, packet snapshot3.245, packet test2.623 and temperature
1.407 ns also pass their independent bounds. The remaining slow/hot setup
failure is−0.086 ns, HIP `txavl|reads_cntr[4]` through the burst adapter and
DMA waitrequest/collision logic to `dma_0|...|last_write_data[60]`. Relationship
4 ns, data delay4.056 ns, skew−0.096 ns. This is a different path from seed2's
completion-buffer input. No third seed-only retry is planned.

SOF `f3294c330a8a48f1599181a83a32558d58426619a8787543d97b3c62b9797653`
is **REJECTED**, never loaded. All1084 compiler inputs and SOF hash-match;
all203 pins, fitted PLL8/33 ratio, separate packet/ADC globals and actual clock
query pass. Coverage rows are identical to seed2 and the prior packet image.
Resources43484 ALMs (25%),63814 registers,323 RAM blocks,1 DSP,21 PLLs;
fitter warning codes/counts unchanged. The source annotation comparison still
matched all194 live hardware files at this review, before subsequent source
edits. Archive (internal record, not published).

The next topology uses the installed Avalon-MM bridge to register commands,
responses and waitrequest, including its skid buffering. It sits only between
the DMA masters and the existing2-MiB HIP host window. DDR stays at0x200000,
BAR/control/IRQ paths stay separate, and the native8/16-byte bus widths and
eight-pending-read HIP limit are preserved. Control pipelining now uses the
known native width, avoiding the combined image's unnecessary128/64 conversion.
Four generator fixture groups pass. A fresh source-frozen generic-bridge
generation at `build/catapult-combined-hostpipe-awhzvob2/` passes; it predates
the subsequent queue observer and is not eligible for a hardware load.

The observer wraps unchanged installed bridge RTL. It counts accepted writes
until downstream delivery, outstanding read beats until response delivery,
and incomplete write bursts. Busy extends the existing DDR window interlock;
accounting faults latch busy, inhibit new commands and report error15. Reset
cancels local state and is explicitly **not** a host DMA drain proof. The
observer does not cover the HIP's internal posted queues or host visibility.
Both64/128-bit variants pass Icarus/Verilator burst1/4/127, stalls, pending-work
visibility, reset cancellation and malformed/unsolicited-response faults.
Two installed vendor reset-constant width warnings are waived only at their
exact file/lines; our RTL and bench warnings remain fatal.

The C helper now waits for aggregate path idle after DONE, bounds host-payload
visibility polling and retains mappings without a reset if an operation fails
after GO. Idle/Transactions Pending alone cannot release failed, unproven work.
Twelve C/harness groups pass, including the stronger release-policy predicate.
The previously frozen trial helper is older and must be replaced/retested in a
new package. Latest full validation, observed-component generation, actual
generated-DMA composition and a fresh fit remain required before hardware.

An exploratory `get_all_assignment_names -family {Stratix V} -module map`
query without a project failed inside Quartus PJC (`Unsupported smart action`);
its log is `build/pcie-fanout-query-20261019/assignments.log`. No project or card
action occurred. Fanout assignments were not applied: the new measured critical
path instead motivates the registered host boundary above.

The actual generated native128 DMA is now composed with the observed bridge
in both simulators. Both directions pass16/64/2032-byte transfers (bursts1/4/127),
read-response gaps, destination stalls and exact payload/byte-enable checks.
Three forced-stall cases confirm stock DMA DONE precedes host-path drain;
the observer remains busy until delivery. Evidence:
`build/generated-dma-pipeline.5Y772j/`. Qsys arbitration/burst splitting and
the physical PCIe/DDR interfaces are not simulated by this fixture. The real
allocator/ownership/CDC path also passes both simulators with host busy/fault
interlocking added: `build/dma-host-owned-check-25d7532n/`.

Fresh `build/catapult-combined-observed-5axznz3l/` freezes402 source inputs
including the observer and metadata; generation is running. Full latest-source
host check is `fpga-mcp-job-tt4w3m3m`. The earlier generic-only prototype and
its402/394-source distinction must not be used as observed-image provenance.
No fitted observed image or new hardware result is claimed.

The first observed generation stops at catalog registration, before Qsys
generation or Quartus compile: the Java catalog Tcl subset does not implement
`file normalize`. A focused catalog retry also rejects string `eq` in `expr`.
Metadata now uses `file join`, explicit foreach fields and numeric comparisons;
the actual catalog scanner passes with no errors. Original failed frozen
sources/logs remain at `catapult-combined-observed-5axznz3l`.
Fresh `build/catapult-combined-observed-00wpyka8/` contains the corrected
metadata and is generating. Full host job `fpga-mcp-job-tt4w3m3m` passes with
exit0 for the RTL/helper/test increment; catalog fixes are separately validated
with the real scanner, and subsequent complete validation remains required.

The next frozen generation (`catapult-combined-observed-00wpyka8`) passes
catalog registration but fails system validation: the generator used
`dma_host_pipe.clk`, whereas the catalog interface is `clock` (its RTL port
is `clk`). This left the bridge clock disconnected and prevented HDL output.
Corrected generator topology now checks exact clock/reset endpoints alongside
health wiring in both native-width fixture cases. Four transport and nine
legacy topology groups pass. Fresh generation is
`build/catapult-combined-observed-w9lrd_cw/`, with402 frozen source inputs and
no copied generated database. Neither failed generation compiled or touched
hardware.

Fresh trial package `build/combined-platform-trial-uqyqvy2q/` now includes the
hardened helper, rebuilt native128/16-KiB binary and current transitive host
sources. Twelve frozen C/harness groups,21 frozen workflow groups, actual
packet/temperature/mmap helper fixtures and eight synthetic-device outer-runner
recovery cases pass. Its27 source/tool/evidence inputs are hash-recorded. No
candidate SOF is staged and its review remains NOT_ELIGIBLE. This supersedes
the old package for future separately reviewed hardware work.

The corrected402-file source is also preserved outside disposable build output:
observed-pipeline source checkpoint (internal record, not published).
That checkpoint preserves source identity, not fit or physical acceptance.

The corrected frozen generation completes with exit0. Its emitted HDL places
the observed bridge on the same `idt_ctrl_clk_clk` net driven by DUT coreclkout,
with the shared reset controller and both health outputs wired into the enabled
DDR target. `generated-connectivity-review.json` records the exact HDL hash and
native128 profile. The real final generated DMA plus current bridge passes
Icarus/Verilator again at `build/generated-dma-pipeline.WPymIq/`; both directions
cover1/4/127-beat bursts and all three forced DONE-before-drain cases. That
fixture excludes Qsys arbitration/burst splitting and physical interfaces.
The compilation runner waits for full host validation before starting stages.

Full host job `fpga-mcp-job-v7z7d0qy` passes with exit0. The ensuing synthesis
rejects the observed candidate after16 seconds: error10228, duplicate
`altera_avalon_mm_bridge` declarations. The wrapper metadata copied unchanged
vendor RTL as `catapult_vendor_avalon_mm_bridge.v`, while the stock control
bridge copied identical bytes under its canonical name. Both files compare
identically. Metadata now preserves `altera_avalon_mm_bridge.v` so Qsys can
share the file. A real-Tcl metadata fixture records emitted files and guards
that canonical name; five transport groups pass. No fit/load occurred.

Fresh402-file generation is `build/catapult-combined-observed-zw9aclsr/`. Its
runner additionally requires a single canonical bridge QIP entry and exact
installed-vendor byte equality before compilation. The build-local compiler
runner also now returns failure when any stage fails; previously its process
exit was0 even though the recorded map exit3 correctly prevented all reviews
and hardware eligibility. The old stage results remain authoritative.

The canonical-filename generation completes with exit0; its topology gate passes
including exactly one shared vendor QIP file and byte equality to the installed
source. Its final generated DMA core passes paired integration at
`build/generated-dma-pipeline.eIIdYG/`. Source/generation evidence is preserved
in the canonical-generation checkpoint (internal record, not published).
Compilation still waits for host job `fpga-mcp-job-q36po3ml`; the validation
started after the last filename/test edit is queued behind that job.

Full host job `fpga-mcp-job-q36po3ml` passes and starts synthesis of the canonical
image. Later job `fpga-mcp-job-1i31c132` stops on a fixture environment issue:
Quartus's Tcl wrapper emits an unavailable `en_US.UTF-8` locale warning, which
the new catalog test correctly reports as unexpected stderr. A brief system-Tcl
selection avoided the wrapper but skipped the case because no system Tcl exists.
Final fixture instead uses the available Tcl and explicitly supplies `C` for
LANG/LC_ALL/LC_CTYPE. All five cases pass with an unavailable parent LC_CTYPE.
The running full check `fpga-mcp-job-4yjeotsg` began during the temporary skip,
so its five-case group has one skip; `catalog-test-locale-fix.json` records the
final no-skip supplemental result. Only the test fixture changed after freezing
the402-file candidate; RTL, metadata and constraints remain unchanged.

All203 emitted pin assignments match the physically exercised packet-startfix
image. `pin-constraint-baseline-comparison.json` records exact QSF hashes. Final
routed pins/clock/timing review is still required. The existing ABI0.3–0.6 lab
control/event driver also compiles against host6.12.90 headers at
`build/platform-driver.OmQLzD/`; it was not loaded and is not the combined
ABI0.11 DMA driver.

Canonical-image synthesis completes with exit0 (297 warnings), followed by
both strict packet/temperature preflights, planning and the clock-plan gate
with exit0. All1088 captured compiler inputs still match. Synthesis warning
code counts introduce none and remove three10036 unused-register warnings
relative to the first combined fit; body/coverage review remains separate.
Full host job4yjeotsg finishes exit0, with its one temporary Tcl skip covered
by the final five-case no-skip focused run. Fitting is running.

The independent configuration-memory probe fits one CRC hard block with zero
physical pins and both external CRC_ERROR pin/internal scrubbing Off. No
assembler/programmer was invoked; [preserved evidence and next boundary](CONFIGURATION_CRC_MONITOR.md).

## Observed accounting fit: rejected; arithmetic path revised

All10 stages complete, with SOF
`0dce3269b03e105223e33a502d8c7ee64bba89c6fd4d9c27b7bdc1df6974ba9f`.
MCP rehashes all1088 inputs and this SOF successfully. All203 final pins and
fitted clock resources pass; postfit clock query exits0. Coverage's5670
normalized rows exactly match the earlier reviewed limitations. Raw maxima
are request7.179 ns, response6.894 ns, packet2.030 ns, test2.184 ns and
temperature1.259 ns: all pass.

The image is nevertheless REJECTED for slow/hot setup−0.803 ns and slow/cold
−0.429 ns. Worst path: Qsys write translator `end_beginbursttransfer` through
command mux, `invalid_command`, acceptance gating, read-next add/sub arithmetic
and sticky fault enable. Relationship4 ns, data4.741 ns, skew−0.057 ns.
It is in our observer, not the old HIP credit path. No load occurred.
Complete rejected-build archive (internal record, not published).

The revised observer uses independent16-bit issued/completed counters. Accepted
reads add burst length under a register enable; completion/write counters each
increment under their own enables. Debt/fault checks depend on registered
counts, removing the late command-to-two-adders-to-fault chain. A high-half debt
guard faults before a full modulo wrap can masquerade as empty. The catalog's
legal read debt is at most8*128 beats and write buffering is only a few beats.
Each64/128-bit paired bench now transfers66,040 writes and66,040 reads without
reset and tests excessive unreturned debt before wrap; all pass at
`build/dma-host-pipeline.NPXClw/`. The actual generated native128 DMA also passes
both directions/stalls/DONE-before-drain at `build/generated-dma-pipeline.h3bZ1B/`.
Five generator and12 C/harness groups pass.

Fresh402-file generation is `build/catapult-combined-accounting-86m5bvjc/`,
with full host job `fpga-mcp-job-8pipaliu`. Metadata/constraints and host helper
are unchanged; there is no generated database reuse or hardware action.

## Broader endpoint review and registered boundaries

A read-only TimeQuest query with `-nworst 1` avoids letting20 variants of one
fault endpoint hide other failing destinations. Its512-path report remains
capped with512 negative endpoints; it is not an exhaustive list. It identifies
DDR target IDLE/backpressure→DMA FIFO−0.546 ns and control width-adapter
use_reg→allocation-command registers−0.529 ns, alongside internal vendor and
control/event paths. Source/query evidence is at
`build/accounting-endpoint-query-c7pfz4s2/`. The accounting-only86m5bvjc map
was deliberately terminated before fitting; its source/generation checkpoint
remains valid and `superseded.json` explains the stop.

The new topology observes/registers both DMA routes and extends the DDR selector
interlock through both added queues. DDR stays at0x200000; its local pipeline
address width12/span4096 is elaborated independently of the host21/span2MiB.
An actual Tcl fixture verifies both spans. A native-width control ingress stage
is retained, with a32-bit CSR stage after width conversion to isolate both sides
of the adapter. Six generator/Tcl groups, nine legacy topology groups and three
emitter groups pass. `dma-both-path-owned-ap6t70t9` passes the real allocator/CDC
path in both simulators, including both busy/fault inputs.

The installed DMA bridge's skid-buffer data enables also appear among failing
paths. The replacement owned FIFO stores two complete commands; upstream
backpressure depends only on registered occupancy. Downstream acceptance advances
only its read pointer/occupancy, avoiding the late-to-wide-data-enable path.
Responses retain one register stage. All original payload/backpressure/reset/
fault tests and66,040-beat wraps pass in64/128-bit paired tests
(`dma-host-pipeline.pFBeNa`). The generated native128 DMA plus both FIFO paths
passes both directions/1/4/127-beat commands with stalled destinations; all six
cases exercise DONE before aggregate drain (`generated-dma-pipeline.VhtNRI`).
These exclude Qsys width/arbitration/burst conversion and physical interfaces.
Queue full/illegal-occupancy guards were tightened afterward; the final complete
check is `fpga-mcp-job-enq2u2wg`.

The earlier mf718fvy generation succeeded but is superseded without compile.
Fresh402-file `build/catapult-combined-fifo-m08uth1w/` contains the FIFO, both
DMA paths and two control stages. Generation and final full host validation run
independently; compilation waits for both and exact topology/vendor-file gates.
No timing exception, board pin, PHY parameter or host helper was relaxed.

Final generation and emitted-HDL connectivity checks pass. The exact full
host-only check `fpga-mcp-job-enq2u2wg` exits0, including both widths' final
FIFO guards (`dma-host-pipeline.GymXCS`). The actual freshly generated DMA
passes Icarus and Verilator with both FIFO routes (`generated-dma-pipeline.dqELPl`),
including all six DONE-before-drain cases. All402 live tested input hashes
match the frozen snapshot. Compilation starts with1097 captured compiler
inputs; timing and hardware acceptance remain pending.
Source/generation/test archive (internal record, not published).

The broader read-only endpoint query is also
preserved (internal record, not published), with subsequent
MCP verification of all1088 rejected-build inputs and its SOF. The initial
100-path summary parser was corrected to exclude numeric Data Arrival tables;
its original report and the separate512-endpoint report are unchanged.

## FIFO fit: rejected; storage and BAR ingress revised

`catapult-combined-fifo-m08uth1w` completes all10 stages. SOF SHA256
`7b8d597ba31a27f9b8e56db7f8290a189b1bf3bb282784172561f901ed1924ce`
is **REJECTED before loading**: slow85 setup−0.700ns/TNS−242.688ns and
slow0−0.309ns. Other corners' setup is+.272/+.354ns; minimum hold+.020ns.
All203 pins, exact8/33 packet PLL, distinct ADC global clock and the postfit
clock query pass. All raw bounds pass: request8.701, response7.204,
packet snapshot2.323, packet test1.941 and temperature1.574ns. Coverage's5670
table rows have identical sets/counts to the preceding rejected build, with
different ordering. Fitter warning counts/codes match; synthesis adds exactly
two276020 warnings for inferred command RAM and read-during-write bypass.
Complete archive (internal record, not published).

A fresh512-distinct-endpoint query (`fifo-endpoint-query-cdbjv_cn`) finds
occupancy→whole-command zeroing→read/write flags→occupancy at−0.700ns;
155-fanout gating and long routes dominate. DMA RAM→inferred DDR-queue RAM
inputs miss−0.660ns. BAR2 inventory burst-adapter→HIP limiter misses−0.648ns.
The capped query also exposes other vendor/control/reset paths; addressing
these three chains does not guarantee complete timing closure.

The queue now uses two explicit register vectors. It captures changing input
payload only into a free slot and publishes that slot only on acceptance.
This removes late valid/command-validation logic from the wide data enable.
Occupied data remains stable; full queues freeze both slots. Idle payload is
unspecified, while read/write strobes are explicitly zero when empty/reset.
Dequeue depends on nonempty and downstream readiness, not the wide output mux.
A conservative busy register retains activity for an extra idle cycle;
current input/response assertions still close arrival-cycle gaps.

All BAR0 services now sit behind the existing native ingress; each board-clock
crossing is preserved. A separate native BAR2 bridge retains all existing
CRA/DMA/inventory addresses and supports128-beat bursts/eight pending reads.
Its source/template selection is explicit, independent of the DMA module
loop. Eleven topology groups (including full address/parameter preservation
and duplicate refusal) and six profile/Tcl groups pass. Paired FIFO tests add
idle-data/byte-enable/address changes while one occupied entry is stalled;
payload, drain, reset, fault and66,040-beat wrap checks pass in both widths.

Fresh402-file `catapult-combined-flops-20jr8x0n` generation and exact full host
job `fpga-mcp-job-nwy6zdqf` are running. The11-stage runner adds a postmap
storage gate: both queue instances must report zero block-memory bits and no
inferred RAM before fitting. Strict positive four-corner timing, raw bounds,
pin/clock review and separate hardware acceptance still apply. No exception,
clock rate, physical pin or host-helper contract was relaxed.

Generation, all emitted BAR2 address parameters, sole BAR0/BAR2 ingress routes
and the203 unchanged pin assignments now pass. Exact frozen402-source full
job `fpga-mcp-job-nwy6zdqf` exits0. The actual generated DMA core passes paired
simulation with the revised queues (`generated-dma-pipeline.1smiGw`).
Synthesis is running. The storage gate also correctly rejects the actual
previous image's inferred-RAM report in its negative fixture.

Independent actual-fabric integration now fills a functional test gap:
`generated-ddr-fabric.4dH8Xz` uses the generated128-to64-bit DDR interconnect,
width/burst splitters/response joiner, owned FIFO/target and a stalled modeled
backend. All48 cases pass1/4/127-beat writes/readbacks across16 stall phases,
alternating full and partial byte enables. Every case observes zero idle
cycles before the remaining modeled writes issue; it also waits for backend
completion. This does not prove arbitrary adapter drain or physical DMA.
Icarus cannot parse the unchanged vendor assignment patterns; Verilator passes
with generated/vendor-only diagnostic scopes. The added reusable test/script
are auxiliary to the already frozen FPGA inputs, and supplemental portable
job `fpga-mcp-job-mf_gleec` passes (exit0) for the extended workspace. See
[test scope](DMA_TRANSPORT_PROFILE.md#generated-ddr-fabric-integration-test).

Synthesis now exits0 in13m47s, followed by the new storage gate and packet
preflight with exit0. Both queues report zero block-memory bits and no inferred
RAM; dedicated register counts are549 host /531 DDR. All1103 captured compiler
inputs still match through the MCP reader. Synthesis emits293 total warnings;
coded counts introduce none and remove three10036, one10230 and both276020
inferred-RAM warnings relative to the previous fit. This proves the intended
storage structure, not routed setup timing. Temperature preflight and physical
planning are next. Supplemental portable job `fpga-mcp-job-mf_gleec` also
finishes with exit0.

Temperature preflight, physical planning and clock-plan review now pass too;
fitting is running. No compiler inputs changed.

An independent no-pin probe (`stratixv-fit-options-probe-ydnkm57n`) establishes
that this exact device/tool accepts and applies
`PHYSICAL_SYNTHESIS_COMBO_LOGIC ON` and
`PHYSICAL_SYNTHESIS_REGISTER_DUPLICATION ON`; register retiming remains Off.
Map/fit exit0 with76 ALMs,74 registers,131 virtual ports and zero physical pins.
No assembler/programmer ran. This is option-availability evidence only, not
proof of timing benefit or suitability for the combined CDC/reset design.
The frozen combined candidate is unchanged and still uses its previous
defaults. A later change needs actual failing-path justification and fresh
full timing/coverage review; it must not substitute for architectural fixes.
Sources/reports and unchanged installed vendor help are preserved at
`<corpus>/docs/stratixv-fit-options-20261019/`.

The revised fit and assembler finish with exit0. Resources are44,017 ALMs
(26%),65,885 registers and323 RAM blocks, down from334 in the preceding
inferred-RAM image. SOF SHA256 is
`f950776ac6a756a356df0c89ed0114cfecff03e8172ffde47addc284c8e9190a`.
The first completed slow85 setup summary is still−0.478ns, so this image is
**REJECTED before loading**. Remaining corner/bundle reports continue; a
read-only512-distinct-endpoint query is scheduled after all11 stages. The
prepared trial remains ineligible and no candidate image is staged.

All11 stages finish with exit0. Final slow0 setup is−0.127ns; fast corners
remain+.272/+.354ns. Hold minimum+.035ns, recovery+.303ns and removal+.079ns
are positive. All203 pins and postfit clocks pass. Raw maxima are request7.363,
response6.011, packet snapshot2.619, packet test2.649 and temperature1.603ns;
all pass. Coverage's5670 normalized rows exactly match the preceding reviewed
limitations. All1103 inputs/SOF hashes match after the read-only query.
Complete rejection archive (internal record, not published).

The512-path query includes453 negative endpoints, led by inventory-adapter
byte-enable/ready→wide limiter pipeline−0.478ns and DMA translator
`end_beginbursttransfer`→DMA FIFO−0.400ns. Smaller control/reset/HIP paths
remain. The previous occupancy-to-wide-zeroing critical chain is gone; this
does not make the remaining453 endpoints acceptable.

The next source change enables physical combinational synthesis and register
duplication **only** for combined DMA+packet projects; register retiming is
explicitly Off. Installed help and the exact-part zero-pin probe establish
that these are available performance options, not timing exceptions. No RTL,
constraints, clocks, addresses or seed change. Three existing project-emitter
groups and shell syntax pass; full host job `fpga-mcp-job-pumur2co` is running.
Fresh405-file generation `catapult-combined-physical-ckdyjbxh` succeeds and its
emitted option assignments/topology pass. The12-stage runner adds a postfit
gate requiring actual applied On/On/Off rows before assembly. Its isolated
fixtures reject the actual disabled fit and accept the exact-part enabled
probe. Source/generation identity is preserved; no database is reused and no
hardware operation has run.

Full host job `fpga-mcp-job-pumur2co` now exits0 and synthesis starts. The
generated library has300 identical files; only DMA RTL differs by operand
order in two bitwise-AND expressions. The exact newly emitted DMA therefore
reruns and passes paired simulation (`generated-dma-pipeline.4H5B5i`). The
actual DDR fabric and owned RTL are byte-identical, so its prior48-case
functional evidence remains applicable; fitted timing is still unqualified.
Source/generation/test archive (internal record, not published).

Synthesis finishes with exit0 (13m10s). The storage gate confirms zero
block-memory bits in both explicit queues:531 DDR and549 host registers.
Packet/temperature preflights, physical planning and clock-plan review pass;
fitting starts. No compiler input changes are reported.

The physical-options fit finishes with exit0 after28m52s. Resources are45,202
ALMs,66,073 registers,323 RAM blocks, one DSP,21 PLLs and203 user pins. The
postfit gate confirms actual combinational optimization/register duplication
On and retiming Off before assembly. Map/fit coded warning counts exactly
match the preceding candidate (285/34, no added or removed codes). Final
timing/bundle/clock checks remain pending; no hardware eligibility is granted.

All12 compile/report stages subsequently exit0, but the strict report review
rejects hot setup−0.356ns. Cold setup improves to+0.150ns; fast corners remain
+0.272/+0.354ns. Minimum hold is+0.020ns, recovery+0.776ns, removal+0.066ns
and pulse width+0.094ns. Compiler stage success does not override failing setup.
This candidate is **REJECTED before loading**; the endpoint-localization query
continues. The known ABI07 card image and unstaged trial remain unchanged.

The distinct-endpoint report finishes with512 paths and151 negative endpoints
(versus453 previously). Of these,127 are the DMA FIFO's `last_write_data` bits
(128 such destinations occur overall, including one positive path),
led by shared reset → owned queue `s_waitrequest` → vendor collision/data-enable
logic at−0.356ns. The next broad group is CRA-adapter byte-enable/backpressure
to the wide limiter pipeline at−0.036ns, with22 negative destinations; two
remaining negative paths target the DMA read selector. All203 pins and exact packet/ADC clock
checks pass. Raw request8.335/response7.110ns and snapshot maxima pass their
unchanged bounds. All1107 compiler inputs and the final SOF rehash correctly.
The5670 normalized coverage-report rows exactly match the preceding fit,
preserving the same explicit vendor coverage limitations rather than claiming
complete signoff.
[Complete rejected-image archive](checkpoints/2026-10-19-physical-options-rejected.json).

### Local reset-admission boundary

The next owned RTL change replaces the direct reset term in upstream
`s_waitrequest` with a local `admission_ready` flip-flop. Asynchronous reset
clears readiness immediately; readiness rises on the first local release edge,
so a held request may only be accepted on a later edge. Other queue reset,
output-strobe inhibition and accounting behavior stay unchanged. No timing
exceptions, clocks, constraints, vendor RTL, seed or physical options change.

The new paired64/128 test holds a legal request through reset/release and
checks immediate inhibition, no first-release-edge acceptance and exactly-once
delivery. All existing66,040-beat-per-direction rollover/stall/fault cases pass
in both simulators (`dma-host-pipeline.5VbLIm`). Actual generated DMA plus the
revised owned queues also passes paired simulation
(`generated-dma-pipeline.W6ycUJ`). These are functional tests, not routed proof.

Fresh405-file `catapult-combined-admission-auca1gd8` freezes only two changed
inputs, owned queue RTL and its test. Generation and full host validation
`fpga-mcp-job-uszelb5_` run; the same12-stage compile and strict review follow
only after both pass. No candidate SOF is staged and no hardware action ran.

An isolated negative regression run instantiates the previous frozen queue
with the new fixture. It fails exactly at `reset release admitted before local
clock`, confirming the new acceptance test distinguishes the intended behavior.
[429-file source and focused-test archive](checkpoints/2026-10-19-reset-admission-source.json).

Fresh generation/topology now pass. The emitted DMA differs only in two
bitwise-AND operand orders in addition to the intended owned queue change;
the exact new DMA therefore reruns and passes paired simulation
(`generated-dma-pipeline.PYHu8s`). The actual new DDR fabric plus owned queue
passes48 partial-byte/stall cases in Verilator (`generated-ddr-fabric.Jlah6O`),
with the same explicit Icarus vendor-parser skip. All405 frozen source hashes
still match. Full host validation remains running before compilation.
Generated library and test archive (internal record, not published).

Full host job `fpga-mcp-job-uszelb5_` finishes exit0 after521s; its final paired
queue test evidence is `dma-host-pipeline.QRA7XM`. The frozen runner starts
synthesis. No source or eligibility boundary changes accompany this transition.

Synthesis then passes with zero errors after13m15s. Its coded-warning
multiset exactly matches the predecessor (285;293 total warnings). The zero-RAM
queue gate passes with532 DDR/550 host dedicated registers, each one higher
than before, retaining the intended local admission register. Packet preflight
passes; temperature/planning/fitting follow. Routed timing remains unqualified.

### BAR2 inventory leaves included

A follow-up replaces constant inventory response stubs with all eight actual
generated PIO instances, driven by modeled external snapshot values. The top
deduplicates them to `pcie_x1_inventory_word_1_pio`; this mapping is verified
against the exact emitted top after the initial per-instance-name fixture
failed to elaborate. No vendor source was changed.

Verilator passes3,488 host commands:1,344 writes and2,144 reads, including64
CRA bursts. There are6,240 read-response beats (4,160 from bursts); the fixture
prints7,584 writes-plus-response units. Each of16 stall phases now reads all
eight PIO data words plus24 reserved words, checking actual one-cycle PIO
latency and zero padding. Byte-write preservation, four outstanding mixed
reads, actual DMA CSR and CRA-model burst checks remain. CRA storage/PIO input
values are modeled; HIP/upstream interconnect8, actual CRA, payload DMA and
physical timing remain outside scope. The prior Icarus vendor-parser skip
still applies. No active compiler source or hardware operation changes.

The314-file archive preserves probe, exact unchanged generated library/top,
all logs and offline reproduction:
`<corpus>/docs/generated-bar2-pio-fabric-20261019/`.
Manifest SHA256:
`dbf46f8892d8ce088f3505d423877200c8230e83b284f691577368f186cf044c`.

### Generated BAR2 control-fabric qualification

**CONFIRMED offline:** `build/generated-bar2-fabric-probe/` passes3,040
Verilator transactions on this candidate's unchanged native128 BAR2 ingress
bridge, actual `pcie_x1_mm_interconnect_0` and actual DMA CSR. The test models
eight inventory PIO values and CRA storage with periodic waitrequest across16
phases. It exercises all four32-bit native lanes,16 CRA word slots,1,024
single-byte writes preserving other bytes, DMA address/length/control access,
and mixed inventory/CRA/DMA read ordering with four outstanding reads observed.
Exactly1,280 CRA writes are accepted. DMA GO remains clear and payload master
ports are stalled. This excludes the HIP/upstream interconnect8, actual CRA
implementation, PHY, timing and hardware; it is not a packet/payload trial.

The initial serial probe passes752 transactions. The first overlap fixture
incorrectly indexes its modeled CRA as word-addressed; the generated translator
explicitly uses `AV_ADDRESS_SYMBOLS=1` (byte addresses). Final expected reads
are derived independently from the stimulus, and the extended probe passes.
Icarus cannot parse unchanged vendor assignment patterns. Verilator lint-only
hits an internal wide-constant error, while binary generation and execution
pass; no vendor RTL was patched. Exact-file vendor diagnostic scopes leave
owned fixture warnings fatal. The initial failure logs are retained.

The316-file archive includes an executable offline reproduction script,
complete conservative generated RTL library and original notices:
`<corpus>/docs/generated-bar2-fabric-20261019/`.
Manifest SHA256:
`a4d49e788a641e0e857d1b060005adb260245c04b93fc889bb4463b83ed9cff8`.
The probe is separate from the405 frozen compiler inputs and changes no image.

The burst follow-up additionally passes64 CRA-aperture read bursts, lengths
1/4/127/128 native beats across16 stall phases:4,160 exact128-bit responses.
All four32-bit lanes have independently predicted values. Together with the
preceding tests this is3,104 host commands (1,344 writes and1,760 reads),
with5,856 read-response beats. The fixture's printed `transactions=7200`
counts write commands plus response beats, rather than burst command count.

An initial fixture tried a burst across separate inventory PIO apertures and
incorrectly expected routing to advance to each next PIO. The actual generated
router selects a destination from the command's start address; all returned
beats remained at the initial PIO. Final accepted tests stay within the CRA
agent, byte0x2000..0x27ff. This establishes a concrete generated-fabric limit:
split host requests at mapped-agent boundaries; it does not establish physical
CRA register behavior. The [vendor burst specification](https://cdrdv2-public.intel.com/667068/mnl_avalon_spec-683091-667068.pdf)
also describes initial address/count capture by the selected agent. Its indexed
primary excerpt was consulted; full PDF download returned403 and is not archived.

The312-file follow-up preserves final probe, failed cross-agent fixture/log,
complete unchanged generated library/top/Qsys, scoped diagnostics and offline
reproduction script at
`<corpus>/docs/generated-bar2-bursts-20261019/`.
Manifest SHA256:
`7936f22be8689360463e236ea04019ce548a292ff225d38365a22144a2bf025b`.

### Admission candidate routing handoff

**CONFIRMED from saved logs on 2026-10-19:** temperature preflight, physical
planning and clock-plan review finish with exit0. Placement completes;
`quartus_fit` remains active in routing. The automatic strict review and
conditional distinct-endpoint query are alive and waiting for the12-stage
runner. No routed slack, accepted SOF or hardware result exists yet.
The immediately preceding measured gap remains hot setup−0.356ns; this
candidate has not yet demonstrated improvement. The Quartus Tcl backend is
disconnected, but saved-build MCP inspection and the local compiler work.
No hardware action, clock/constraint change or source edit accompanies this
status update.

### Admission fit rejected; command-independent backpressure

**CONFIRMED:** all12 admission-candidate stages finish exit0. Four-corner setup
is−0.331/+0.053/+0.272/+0.354ns; minimum hold+0.015ns, recovery+0.435ns,
removal+0.072ns and pulse width+0.094ns. Fit uses44,939 ALMs,66,094 registers,
323 RAM blocks, one DSP,21 PLLs and203 pins. Strict review rejects the hot
setup failure. All1107 compiler inputs and the SOF rehash; all pins, packet/ADC
clocks and raw bounds pass. Raw maxima are request6.745/response7.263ns,
packet snapshot2.468/test2.467ns and temperature1.618ns. The512-distinct query
finds93 negative endpoints:54 DMA `last_write_data`,21 HIP TX-command FIFO
MLAB `q_b` outputs,17 BAR2 limiter `data1` bits and one HIP completion-buffer
memory input register. The latter groups reach−0.142/−0.021/−0.020ns
respectively; their routes remain separate acceptance items. The measured worst path is
write-translator `end_beginbursttransfer` → address/router selection → owned
DDR-queue `invalid_command` → `s_waitrequest` → vendor FIFO collision/data enable.
[Preserved rejected candidate](checkpoints/2026-10-19-reset-admission-rejected.json).

The next owned RTL change removes the live-command validity term from
backpressure. Admission readiness, occupancy and sticky fault are all local
register state. Internal queue publication and accounting still require a
valid command. A malformed bus handshake is consumed as a protocol fault,
not a memory operation: no downstream command or synthetic completion is
published, and sticky busy/fault keep the operation quarantined. Previously
queued valid commands can drain. This deliberately changes malformed-request
handshake timing; it does not weaken the rule against malformed DDR issue or
claim cancellation/drain after a fault. Legal burst/continuation semantics stay
unchanged. No clock, constraint, seed, physical-option or vendor-RTL change.

Paired Icarus/Verilator64/128 tests pass (`dma-host-pipeline.MAeNel`), including
66,040 beats per direction, stalls, rollover, reset-release admission, all five
malformed classes and previously queued command drain. The old frozen queue
fails the new readiness regression at the expected message
(`ready-negative-23vw1wjj`). Actual generated native128 DMA passes both
simulators with1/4/127-beat bursts and six DONE-before-drain cases
(`generated-dma-pipeline.c5dmwH`). Fresh405-file
`catapult-combined-ready-m43bxxkc` freezes exactly the changed owned RTL/test.
Full host job `fpga-mcp-job-kvs308la` gates its12-stage compile after generation.
This is functional/source progress only; no image is staged or loaded.

Actual generated DDR fabric with the revised queue also passes48 Verilator
cases (`generated-ddr-fabric.xRVRzl`), including all16 backend-stall phases,
partial byte enables, native128→64 splitting/joining and no premature idle.
Icarus retains the unchanged vendor assignment-pattern parser skip.
The 426-file source/test archive (internal record, not published)
preserves the405 frozen files, runner definitions and focused logs. New exact
generation remains a separate prerequisite; using the prior generated library
for these tests is not an identity claim about the next emitted library.

Fresh generation and emitted topology pass. The new DMA differs from its
predecessor only by two bitwise-AND operand reorderings. Its exact emitted
library passes native128 DMA integration in Icarus/Verilator and48 DDR-fabric
cases in Verilator; the vendor-parser Icarus skip is unchanged. All405 frozen
source hashes still match. The 338-file generated integration archive (internal record, not published)
preserves the Qsys, complete generated module library, fixtures and logs.
Full host validation still gates compilation.

Full portable host job `fpga-mcp-job-kvs308la` then passes exit0 after524s.
The frozen runner verifies generation/topology and source hashes and starts
the12-stage compile at synthesis. All source hashes remain stable; no new SOF
is accepted, staged or loaded. The same final timing, pin, clock, raw-bound
and conditional distinct-endpoint reviews remain queued.

### Registered-readiness fit closes the measured setup gap

**CONFIRMED offline:** all12 stages finish exit0. Fitted resources are45,265
ALMs,66,041 registers,323 RAM blocks, one DSP,21 PLLs and203 pins. Setup
minima across hot/cold slow and hot/cold fast are+0.043/+0.263/+0.272/+0.354ns.
Global hold minimum is+0.005ns, recovery+0.723ns, removal+0.070ns and pulse
width+0.094ns. Strict review requires positive slack and zero TNS everywhere
in its required summary; all checks pass. These are small positive model
margins, not a broad robustness or production signoff claim.

All1107 inputs and exact SOF rehash. All203 pins match, packet PLL ratio is
8/33 with a distinct ADC clock, and postfit clock review passes. Raw bundle
maxima are request8.069/response7.093ns, packet snapshot2.535/test1.993ns and
temperature1.363ns. Actual AFI is200MHz/5ns and PCIe250MHz/4ns. Request toggle
uses two synchronizers plus destination state before client capture, leaving
at least15ns; response uses three synchronizers plus source capture, leaving
at least12ns. Held payload/acknowledgment and reset behavior remain unchanged.
Map/fit coded warning multisets and5670 normalized coverage rows match the
predecessor (row ordering differs). Existing vendor/testbus/internal-JTAG
coverage limitations remain explicit. The conditional distinct query skips
because all timing summaries are positive.

Exact SOF is `4b42e9d9224a922fe0d448648a0ddc92c41387a2af3406db75e26d10ca0c96e5`.
[1230-file preserved fit](checkpoints/2026-10-19-registered-ready-fit.json).
A fresh separately reviewed `combined-platform-trial-ready-hj2fwfxm` copies
the hardened host package and this SOF. Actual helper/mmap fixtures,12
admission tests,21 workflow tests and eight outer recovery cases pass. Its
finite volatile procedure begins with baseline/host checks, then packet/DDR
alternation and clean restoration. Uncertain DMA retains ownership and
prevents reset/unmap/reload. This trial does not inject faults or write
persistent storage; its physical result remains pending.

### First physical trial finds a generic capture gap before DMA

**CONFIRMED on our card:** `combined-platform-trial-ready-hj2fwfxm` passes
baseline ownership/JTAG preflight, isolates only the sole-child FPGA root,
loads exact SOF `4b42e9d9224a922fe0d448648a0ddc92c41387a2af3406db75e26d10ca0c96e5`
and enumerates Gen2x1. Ordered temperature is valid31C. Startup memory
qualification reaches READY; receive-only clock observations and both initial
16-frame-per-lane packet batches pass. Before DMA allocation/GO, generic
`load_support.inspect` invokes the old CLI reader, which rejects16-KiB BAR0.
No DMA is attempted. Restoration reloads the exact ABI07 baseline and reaches
READY with3 bad/1,048,573 usable pages; command0/root policy auto, Adaptec
ownership/mount and host coexistence restore. The failure record is retained.

The generic reader was still limited to ABI1..9 and its capture path did not
allow the16-KiB aperture, although the packet helper and decoder did. The
workflow's mocked snapshot tests missed this transport gap. The maintained
reader now validates exact64-byte header and version-specific4096/8192/16384
span in a4-KiB prefix, bounds the remap to assigned BAR, rechecks the header,
and restores the original PCI command on success/error. A real fake-sysfs/mmap
regression covers ABI10/11, wrong span, undersized BAR, changed second header
and command restoration. Existing older-reader cases and21 workflow cases
pass. Full host rerun `fpga-mcp-job-47aff5l_` is running.

Fresh `combined-platform-trial-reader-mgsjvure` changes only the frozen reader
and adds its test; same SOF/helper/containment policy. Actual helper fixture,
12 admission tests,21 workflow tests, reader tests and eight outer recovery
cases pass. The finite volatile retry starts after confirmed restoration;
its result remains pending. No persistent write or fault injection occurs.

### Combined hardware retry passes with exact-image restoration

**CONFIRMED on our card:** corrected frozen-reader retry
`combined-platform-trial-reader-mgsjvure` exits0. The exact same SOF enumerates
Gen2x1, reaches READY with3 bad/1,048,573 usable pages and passes receive-only
packet-clock observation. All eight packet batches pass both active-interval
and retained checks:1024 total correct receive frames, no prior or new
errors, all eight paths. Packet pairs precede DMA and follow each of the three
DMA workflows.64-byte DDR roundtrip, eight isolated4096-byte pages with deferred
reread, and128 full-page write/read iterations with final reread all pass
payload/guard checks and certain cleanup. Ordered temperature is31C at entry
and34C after the workload. Candidate Gen2x1 remains stable at final check.

Each workflow emits `ROUNDTRIP_CLEANUP_COMPLETE`, unbinds VFIO and restores
command0. The outer procedure then restores the exact ABI07 SOF and fresh
startup, with2 bad/1,048,574 usable pages. Root policy returns to auto;
endpoint is unbound/command0, Adaptec aacraid remains bound and the RAID mount
is intact. All observations, restoration and DMA-cleanup flags are true;
there is no trial/recovery error. No flash/EEPROM write or fault stimulus ran.

This closes the bounded combined packet/DDR/temperature coexistence milestone
for this exact candidate. It is alternating traffic, not simultaneous DMA and
packet throughput; production driver, runtime memory faults and inherited
vendor timing-coverage limitations remain open.
[179-file hardware archive](checkpoints/2026-10-19-combined-ready-hardware.json).
The host-only reader change is separately preserved from the frozen FPGA
inputs; no old-source attribution is inferred. Full portable rerun
`fpga-mcp-job-47aff5l_` remains running after the reader change.

The final portable rerun `fpga-mcp-job-47aff5l_` finishes exit0 after493s.
[Preserved host check](checkpoints/2026-10-19-combined-reader-validation.json).
The successful retry's before/after kernel logs contain22 new lines and no
new matches for fatal/uncorrected AER, BUG/Oops/panic, OOM, storage I/O error
or aacraid reset/error. This bounded log observation is not general host
recovery qualification. All three major archive manifests/files rehash and
updated document links resolve; final Git whitespace check passes.
