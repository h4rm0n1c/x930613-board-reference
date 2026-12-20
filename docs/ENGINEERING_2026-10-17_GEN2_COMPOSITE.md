# Gen2 composite DDR/QSFP integration — 2026-10-17

## Scope

Carry the [measured Gen2 x1 setup](ENGINEERING_2026-10-17_PCIE_CONFIGURATION_AUDIT.md)
into the application demonstrator: x8-capable PCIe1 HIP at a Gen2 maximum,
128-bit Avalon, allocator-owned DDR DMA, and ABI 0.8 dual-QSFP diagnostic
mailboxes. PCIe2 remains absent. Both QSFP PCS RX/TX and PMA resets stay
asserted; MII TX inputs and module sideband controls remain inactive.

Exact build command:

```sh
PCIE_GEN2=1 PCIE_LANE_MASK=x8 CATAPULT_DDR_DMA_TARGET=1 \
CATAPULT_QSFP_DIAGNOSTICS=1 CATAPULT_CONTROL_PIPELINE=1 \
bash scripts/build-catapult-diag.sh
```

Fresh project: `build/catapult-diag.PUlz0D/project/catapult_diag`.
Generation inputs: `build/pcie-x1.G6kqBN/` and `build/ddr3-bist.zRBrFk/`.
Combined transcript: `build/combined-gen2-ddr-qsfp.log`.
Seed remains 2. No seed search or new timing exception is part of this build.
Compile/timing, source/pin review and a separate volatile-load review must
complete before any hardware acceptance claim.

## Host compatibility

The old DDR harness rejected 0.8 solely because it required ABI 0.7. The
0.8 RTL preserves the exact DDR header, directory and service registers and
adds QSFP windows. The workflow and C helper now admit exactly 0.7 and 0.8;
the native layout, DDR interface/readiness, allocation, IOMMU, BME lifetime,
cancellation and cleanup gates remain in force. No QSFP command is issued
by the DDR test path.

Targeted offline workflow and C-harness tests passed. The C self-test calls
the real admission function against exact 0.7/0.8 fixtures, unknown minor and
major versions, a changed header, unknown DDR interface and failed memory.
Both Python ABI variants retain failed-memory, in-flight/unacknowledged
allocation and missing DDR-service rejection. All 18 workflow tests, eight
C-harness tests and `SIM_JOBS=8 make check` passed (exit 0). Logs are
`build/combined-gen2-{workflow-tests,harness-tests,make-check}.log`.
These are host tests, not a physical ABI 0.8 transfer result.

## Acceptance sequence

1. Confirm generated DUT/helper are both Gen2, x8 remains selected, DDR target
   is real and QSFP diagnostics report 0.8. Review all fit/timing corners and
   the earlier QSFP CGB hold path without blanket exceptions.
2. Preserve exact candidate/source/reports and known ABI 0.7 rollback image.
   Review volatile loading separately; isolate only the unbound FPGA root,
   require fresh root/config/BAR agreement and preserve Adaptec/mount/JTAG.
3. After startup qualification, require READY and a current idle allocator,
   then run a bounded owned-page round trip at measured Gen2 x1. Verify guards,
   DMA/transaction drain and host-state restoration before further work.
4. Qualify reset-held QSFP mailbox/CSR response separately. A timeout remains
   invalid/fenced status, never a healthy or link-down reading. No PHY reset
   release, module-control write or cable/link claim is implied.

If QSFP timing blocks this combined image, preserve the failure and advance
the Gen2 DDR payload profile independently; do not defer the whole card to a
single unresolved PHY timing model.

## Earlier hold-path classification

**CONFIRMED from the archived fitted report, not a new card measurement:**
the seed-2 Fast 900mV 0C minimum of +0.004 ns was a PHY0 TX gearbox
`gbstate[4]` to `gbstate[4]~DUPLICATE` path. Both launch and latch use the
same TX CGB `pclk[1]` clock; relationship 0.000 ns, clock skew 0.019 ns,
data delay 0.169 ns. Thus the CGB name identifies the clock, not a data
endpoint inside the CGB. Evidence:
`20261017-abi08-final-G8p45U/coverage-review/3-hold.rpt` in the checkpoint
archive. Keep the same-clock gearbox path timed; it does not justify a
clock-group exception. Current-fit values remain pending.

## First fit: rejected before loading

**CONFIRMED from all four post-fit corners:** compilation finished with
0 errors and 421 warnings, but setup failed at −4.813 ns and recovery at
−2.995 ns. Minimum hold was +0.005 ns and removal +0.019 ns. SOF SHA256:
`70e7d39c219e2d7bb7a75675ca2e48233aebde7f6b1b1f4a10c9f90f91baa301`.
This SOF is **not load eligible** and was never programmed.

The worst setup path is AFI `dma_clock_crossing|response_readdata_q[55]`
to the newly generated Gen2 interconnect's
`ddr_dma_target_target_rsp_width_adapter|data_reg[55]`: datapath 9.209 ns.
The old response exceptions named a different generated limiter pipeline and
therefore did not describe this actual capture point. Merely adding another
generated-name exception would preserve an unnecessarily long asynchronous
path. The worst recovery path runs from `reset_count[18]` through its wide
comparison into HIP `corepor`/`~SYNC_DATA_REG13`, with 7.992 ns data delay.

All 203 fitted pin locations match their assignments. Resource use is
34,433/172,600 ALMs (20%), 259/2,014 RAM blocks (13%) and one DSP.
The QSFP minimum remains a same-clock gearbox-to-duplicate hold path; it is
not the failed PCIe/DDR response path. Five worst-slack QSFP bundle setup
paths per corner were positive with maximum reported datapath 3.597 ns
against their 8-ns bound. Incomplete timing coverage still precludes signoff.

The exact image, full project and generated inputs, source, fitted pin check,
four-corner reports and failed-candidate warning are preserved in
`20261017-gen2-composite/` under the checkpoint root. One copied offline
report script initially refused a stale relative constraint path; the refusal
log is retained. Correcting its path to the existing repository constraint
produced the complete reports without changing constraints or the image.

## Registered response and boot-release correction

The CDC now captures its held AFI response into explicit PCIe-domain data/error
registers after the two-stage completion synchronizer. It publishes valid with
that registered payload and holds both through backpressure. Qsys width
adapters receive synchronous PCIe data; they no longer become implicit CDC
endpoints. Setup remains constrained on the exact AFI-to-capture bundle with
a 6-ns maximum and two-period setup window; hold alone is exempted because
the handshake holds the payload. Post-fit review must also verify actual
bundle datapath against an extra-margin goal of 6 ns, below the two 4-ns
source periods. That raw-delay goal was subsequently missed; the bounded
lab review below records it explicitly rather than claiming it passed.

Boot completion is a preserved one-bit register updated on the same reference
edge as the final counter increment. PERST still asserts HIP reset immediately;
the 100-ms startup policy is unchanged. No hard-IP reset timing exemption was
added.

The expanded CDC test passes Icarus and Verilator, including public output
changes only on PCIe edges, earliest always-ready consumption, held-response
reset cancellation and existing request/response backpressure/orphan drainage.
The same new public-boundary test fails the previous RTL at an AFI completion,
as expected. An Icarus test of the actual inventory RTL's boot logic also
passes all 10,000,000 cycles, PERST gating and counter saturation; missing
generated Qsys modules are explicitly ignored in that focused test, so it is
not HIP simulation. The first full portable run stopped because its exact
PASS-marker matcher still expected the old marker; both matchers were updated
and the subsequent full portable run passed. The final exact-collection
revision also passed `SIM_JOBS=8 make check` (exit 0), preserved as
`build/gen2-cdc-final-make-check.log` and the final checkpoint's `make-check.log`.

The first corrected project `build/catapult-diag.HgeGdq/` was stopped during
synthesis: independent review caught that `*response_readdata_q*` could also
select the newly named `source_response_readdata_q` capture registers. The
source collection now includes the exact hierarchy separator
`*dma_clock_crossing|response_readdata_q*` (and the equivalent error name).
The original corrected source/archive and aborted transcript remain intact.
A fresh seed-2 combined build runs at `build/catapult-diag.qlllvh/`;
outer transcript `build/combined-gen2-registered-final.log`. Final source and
focused test evidence are archived in
`20261017-gen2-composite-registered-final/`. Timing remains pending.

Final reset-source review also retargets the existing synchronizer-only
exceptions from `*reset_count*` to `*boot_reset_done*`, including fitter
duplicates. Destinations are unchanged. The mapped RTL is unchanged; the
original mapping snapshot/generated SDC is preserved separately from the
updated analysis snapshot. Let the original compile finish, then regenerate
the project constraints using the maintained emitter, require identical QSF
and only the expected reset-source SDC differences, and rerun all-corner STA.
This is a constraint-only post-fit review, not a new mapped-source claim or
a reason to repeat synthesis. `stage-source-difference.json` records this
boundary in the final checkpoint. At this stage no hard-IP reset destination
was newly cut; the subsequent soft-controller review is recorded below.

## Final post-fit review for bounded DDR trial

Candidate SHA256:
`e394a83f2beeed6e6b5a6b514fa99ea86b8f5b0d39b7912370f89df8327c871e`.
Fit, assembly and default STA completed with 0 errors and 421 warnings.
The running shell wrapper then exited 2 with an unexpected-EOF error after
its source had been edited during the long Quartus command. The source-length
change is the **INFERRED** cause; current `bash -n` and portable checks pass.
SOF existence/hash and all completed Quartus stages were independently checked.
The original generated project, constraints and reports are preserved intact.

The reset retargeting cleared the remaining setup path. Detailed recovery
reports then exposed the same vendor soft-controller NPOR paths already
handled in standalone `platform.sdc`: HIP reset-model nodes 13/14 and
`altpcie_rs_serdes|any_rstn_r/rr`. The generated vendor RTL identifies the
latter explicitly as a two-stage asynchronously asserted reset synchronizer;
stage-to-stage data remains timed. The fitted HIP reset-model path traverses
`corepor`, driven from `npor_int`. The
[Avalon-MM vendor reset table](https://www.intel.com/programmable/technical-pdfs/683411.pdf)
defines `npor` as asynchronous. The wrapper has a Gen2 soft-reset selection
under `ALTERA_RESERVED_QIS_ES`; the actual fitted soft-controller nodes establish
the mode used here. The composite now applies the existing standalone scope
from the registered boot source to those four exact reset endpoints. Other
HIP data registers and all clocked release paths remain timed.

**CONFIRMED from the final four-corner fitted reports:** minimum setup
+0.116 ns, hold +0.012 ns, recovery +0.576 ns and removal +0.076 ns.
All 203 fitted locations match the assigned locations. Resources are
34,330 ALMs (20%), 259 RAM blocks (13%) and one DSP. The clock model/coverage
remains incomplete: one generated-clock issue, 2,189 no-clock objects, 3,379
multiple-clock objects, 25 inputs and 89 outputs without external delays.
The known reserved PCIe RX clock-model warnings and hard-IP/JTAG/LED coverage
limits therefore remain lab restrictions, not production signoff.

All 68 DDR response capture endpoints were reported at every corner. The
native 6-ns maximum-delay exception passes with minimum slack +3.012 ns,
but **the raw 6-ns routing goal fails**: maximum raw datapath is 6.442 ns.
Installed TimeQuest `set_max_delay -long_help` confirms that its exception
includes clock-network latencies; it is not a data-only routing bound.
**INFERRED from the RTL protocol:** two complete 4-ns PCIe periods precede
capture, giving an 8-ns settling window. The measured raw maximum is 1.558 ns
below that protocol window. For the bounded integrity experiment only, this
supports proceeding while retaining the missed extra-margin goal and incomplete
timing coverage as open production work. No timing number is changed to call
the raw 6-ns goal passed, and no data path is newly false-pathed. Production
work must enforce/review a true data-only bound or add explicit settling time.
QSFP bundle maximum raw delay is 2.524 ns; the unused reset-held gearbox's
minimum hold remains small, so this review does not qualify QSFP traffic.

Final reports are in checkpoint `timing-review-complete-reset/`; preceding
constraint stages and their negative reports remain separate. Source mapping
inputs and final analysis inputs are archived separately, with identical
hardware RTL/Qsys/QSF/Tcl hashes. The QSF and SOF are unchanged by all post-fit
constraint reviews. Final portable checks and separate exact-image load
eligibility must complete before the prepared trial is invoked.

## Prepared physical trial (not executed; first candidate ineligible)

The checkpoint directory
`<archive>` contains
the verified 271-file source archive, exact ABI 0.7 rollback SOF and rebuilt
helper. `run-reviewed-volatile.py` extends the previous measured Gen2 trial
with fresh ABI/startup checks, a 64-byte round trip, eight-page isolation,
and 128 full-page write/read iterations. Root and endpoint must agree on
Gen2 x1 before payload; each workflow also requires Gen2 x1 afterwards.

The procedure refuses source/helper/image hash mismatches and preserves the
single-endpoint/VFIO/IOMMU/BME restrictions. No process-kill timeout is imposed
on a DMA workflow. Any uncertain outcome prevents image rollback and keeps
VFIO ownership/root wakefulness for reviewed recovery. Clean completion
restores the exact ABI 0.7 image, waits for qualification and verifies host
coexistence before restoring the original power policy. No QSFP command,
module sideband change, flash or EEPROM operation is included. This is
preparation, not load eligibility or an executed hardware result.


## Executed final candidate: first DMA quarantined

**CONFIRMED on this card:** final SOF
`e394a83f2beeed6e6b5a6b514fa99ea86b8f5b0d39b7912370f89df8327c871e`
passed the separate bounded-lab review and was loaded by volatile JTAG.
Root and endpoint agreed on Gen2 x1. DDR startup completed and allocation
ID 1/page 1 was acknowledged. The first 64-byte host-to-DDR request timed out
with DMA status `0x00000002`, operation error zero. The helper entered fail-stop
quarantine with BME off; no isolation/sustained run or ABI 0.7 rollback occurred.
The helper PID 470 retains VFIO mappings and buffers, the root remains awake,
and the endpoint's PCIe Transactions Pending was independently clear.
Adaptec binding and RAID mount remained intact. These are observations of this
trial, not a claim that the internal engine drained.

Checkpoint `20261017-gen2-composite-registered-final/` contains the transcript,
`roundtrip-64/`, config-only `quarantine-state.json`, and recovered userspace
stdout confirming allocation. Buffered stdout was read from the paused helper's
libc output buffer via `/proc/470/mem`; no code or registers were injected.
Future helpers use line-buffered stdout to retain those milestones directly.

**CONFIRMED generated-IP difference:**
`build/pcie-x1.mNGmJQ/qsys_generated/synthesis/submodules/pcie_x1_dma_0.v`
has 128-bit read/write ports and a 128-bit FIFO. It derives burst count from
LENGTH shifted right four; control bit 10 chooses 8-byte writes and bit 11
chooses 16-byte writes. Every write consumes a FIFO entry. In old 8-byte mode,
the four entries requested for 64 bytes therefore supply only 32 write bytes,
leaving the write-length counter nonzero with an empty FIFO.

The repository fixture `tests/pcie_generated_dma_width_tb.sv` instantiates that
unaltered generated module with bounded read responses and an always-ready
write sink. Initial bench inspection sampled the synchronous CSR output too
early; fixing the bench read latency produced status `0x2` after four 8-byte
writes, matching the hardware timeout. Native 16-byte mode produced four
16-byte writes and status `0x11` (done/length, not busy). **INFERRED:** this
explains the physical timeout; a corrected hardware pass is still required.

The host helper now provides explicit native 8/16-byte build profiles, native
control modes, aligned lengths and 127-beat chunk limits. Both profiles exercise
the production transfer loop against fake registers, including page isolation,
128-iteration integrity, boundary lengths and cancellation. A generated-source
width is image-specific; ABI 0.8 or link speed cannot be used to guess it.
Recovery of the still-running old helper is a separate operation; replacing its
executable on disk cannot change or release its live mappings safely.


## Reviewed quarantine recovery without reboot (2026-10-18)

**CONFIRMED:** the FPGA was the only child of root `0000:00:03.0`;
endpoint BME was off and Transactions Pending clear. With mappings still held,
the separately reviewed recovery asserted only that root's Link Disable bit.
Four consecutive root status samples were `0xd002`: DLL inactive, training
clear and negotiated width zero. Root Transactions Pending was also clear.
Only after this containment proof was PID 470 terminated. Its supervisors
returned failure and correctly refused ordinary image rollback. The endpoint
was unbound/removed while its link remained disabled, and the known ABI 0.7
SOF was loaded by volatile JTAG. Link restoration and root-only rescan recovered
Gen1 x1, responsive control and a fresh allocation session. Startup qualified
1,048,574 usable pages and two bad pages on this start. Root policy returned
to `auto`; Adaptec remained bound and the RAID mount present. No host reboot,
configuration-flash operation, EEPROM write or QSFP command occurred.

The checkpoint contains `recovery-review.json`, `recover-isolated-link.py`,
`isolated-recovery-result.json` and its full transcript. **INFERRED safety
basis:** an inactive, disabled sole host link prevents FPGA DMA reaching host
memory independently of its stuck internal length counter. This is a narrowly
reviewed lab recovery, not a general driver reset/removal qualification. The
ordinary helper still refuses unsafe release; it was not taught to kill itself
on timeout. A future production driver needs explicit containment/error recovery.

The corrected native128 profile subsequently passed all three physical Gen2
DDR workflows; see the [new measured result](ENGINEERING_2026-10-18_GEN2_DDR_NATIVE128.md).
