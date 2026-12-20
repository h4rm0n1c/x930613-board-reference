# Passive activity capture

This temporary discovery design has input-only observation pads and the known
LED0 heartbeat. It has no PCIe, DDR, transceiver, I2C, UART, flash or EEPROM
controller. Loading it requires the same separately reviewed isolated-root and
exact baseline restoration procedure as the earlier passive observer.

## Capture contract

Source: `hardware/board_inventory/rtl/passive_activity_capture.sv` and
`passive_activity_observer.sv`. The top retains the previous565-pad plan and
pull states. All signals enter two-stage125MHz synchronizers. After four warmup
cycles, capture runs for125000 samples(1ms), followed immediately by125000000
samples(1s). Durations use the nominal board clock, not a calibrated timebase.
Capture begins after configuration, not at power-on.

Every pad has per-window seen-high, seen-low and changed flags. Nineteen detail
channels have high-sample counts, transition counts, first/last transition
sample indices and a first32-event buffer in each window. One event records
all detail-channel values and the mask of changes on that sample. Multiple
changing channels consume one event. Counts continue after event-buffer
exhaustion; a sticky per-window flag reports the omitted events. No counter can
wrap in the configured window length. Zero transitions useffffffff first/last
sentinels. The first early sample establishes the baseline; the late window
includes a transition from the final early sample at late tick0.

Channel order: AK6,AM34,AN30,AN34,AP34,AR34,J6,J22,K22,N20,AW26,AV26,N7,P7,
AB24,AC24,AA25,AB25,AB28. Pad indices are explicitly assigned in the top and
must be checked against the inherited pad plan before load.

The one-shot startup controls are explicitly preserved. The Quartus project
must set `ALLOW_POWER_UP_DONT_CARE OFF`. The first candidate, compiled without
this protection, lost its acquisition engine during optimization and was
rejected offline; it was never loaded. A valid fit must retain thousands of
capture registers and all observation inputs must actually drive logic.
Positive timing or a successful assembler alone is insufficient.

Completed results freeze. JTAG source bits select report pages only. They have
no path to an output, rearm, reset or timing/pull control. The host waits for
completion, reads every page twice, checks identical values and echoed page
tags, and checks the unchanged completion header at the end. A separate native
IDCODE/USERCODE sample verifies the loaded image's recorded assembler identity.
USERCODE is not cryptographic attestation.

## Report format

One `altsource_probe` instance PASC has8 source bits and160 probe bits:
`{16'h5041,8'h01,page[7:0],payload[127:0]}`. Source writes change only page.
Each128-bit payload is four32-bit words, word0 least significant.

| Pages | Payload |
| --- | --- |
| 0 | word0 magic50414350; word1 bit0 done,bit1 current/final phase,bit2 early event overflow,bit3 late overflow; words2/3 window lengths |
| 1–30 | Two windows, each with five128-bit words of seen-high, five seen-low, five changed. Pad0 is least significant; upper padding zero. |
| 31–68 | Nineteen early then nineteen late detail records: high-sample count, transition count, first timestamp, last timestamp |
| 69–132 | Thirty-two early then thirty-two late event slots: timestamp, detail snapshot, changed mask, phase. Only the reported number of slots is valid. Unused slots zero. |
| 255 | Pad count,detail count,{late_used[15:0],early_used[15:0]},event depth |

Other pages return zero payload. The source selector is not used by acquisition.
`scripts/decode-passive-activity.py` consumes saved PAGE lines plus the reviewed
pad plan/detail-name list; it never connects to hardware. It rejects incomplete
captures, duplicate/missing/mistagged pages, wrong geometry, nonzero padding,
impossible counters/timestamps and broken retained-event continuity.

## Interpretation limits

These are digital observations. They cannot establish analog voltage, ground
continuity, external pull strength, component identity or a safe output drive.
Asynchronous inputs can violate setup/hold and short pulses may be missed.
Synchronization/threshold uncertainty prevents treating apparent simultaneity
or complementarity as physical continuity. Detailed and broad synchronizer
paths can differ by a sample. Periodic signals can alias. A static result is a
reason to pursue configuration/routing evidence, not to repeat longer captures
without a new discriminating condition. No user interaction or cable change is
required for this first capture.

## Build only

`bash scripts/build-passive-activity.sh /absolute/path/to/reviewed-pad-plan.json`
creates a fresh ignored build directory and runs Quartus with eight processors.
It validates the part, pad count and detailed-channel mapping before compile.
It never programs or accesses a device. The reviewed inherited plan is preserved
under `passive-observation-20261020/observer/pad-plan.json` in the external corpus.
A newly built image remains unreviewed until electrical, source, retention,
timing and recovery checks pass independently.

## Verification

`make passive-activity-sim` runs Icarus and Verilator against static inputs,
pulses, multi-channel events, boundary attribution, event overflow, read padding
and frozen state. It also checks single-cycle windows with static inputs, no
spurious startup transitions and zero event occupancy. Decoder fixtures verify
valid data and reject five malformed capture cases. The portable `make check`
includes both paths and never programs hardware. Build and physical results
must be recorded separately below before claiming board observations.

## Physical result — 2026-10-21

**CONFIRMED on our card:** all134 tagged pages were read twice with stable
values; the frozen header stayed unchanged. The saved decoder accepts the
complete capture, geometry, padding, counts, timestamps and retained-event
continuity. Native JTAG IDCODE029070DD/USERCODE03B46E44 match the reviewed
candidate. Both windows have546 always-high pads,16 always-low and3 changing.
All seven target pads AK6,AM34,AN30,AN34,AP34,AR34,J6 remain low throughout
125000 early and125000000 later samples, with zero observed transitions.

| Changing pad | Early1ms transitions | Later1s transitions | Later high samples |
| --- | --- | --- | --- |
| J22 | 270 | 433730 | 520688 |
| K22 | 554 | 442412 | 124778779 |
| N20 | 2824 | 3575470 | 4755244 |

Both event buffers fill and explicitly report overflow; each retains only its
first32 events. Full-window counts continue, so these totals are not truncated
to the retained trace. They count synchronized transitions, not physical signal
frequency. J22 was missed by the previous slow captures. Its identity and those
of K22/N20 remain **UNKNOWN**. Disabled input/output classifications in the
community factory notebook make unused/floating behavior a candidate explanation,
not a measured electrical diagnosis. No new net identity follows from this test.

Monitor AW26/AV26 remain low without transactions; IDT N7/P7, both QSFP pairs
and PERST AB28 stay high. All seven known-high detail references return exactly
the full sample count in both windows, independently checking the upper detail
indices and both phases. No other pad has a sampled transition.

**CONFIRMED offline:** final fit uses9271ALMs(5%),15403 registers,567 pins and
zero RAM/DSP/PLL/transceivers. Four-corner board-clock setup slacks are
1.827/2.590/3.728/4.116ns and hold0.100/0.136/0.017/0.035ns. All32 summary
slacks are positive. All565 pad locations/directions/banks/standards/inherited
pulls and post-configuration input cells pass review; LED0 is the sole user
output. The five compile warnings are three specialized-array-index width
warnings(bounds0..37 within38 entries), vendor JTAG implicit/unused ports, and
functional-netlist-only device support. The retained engine and actual report
are verified separately; an assembler success alone was not accepted.

Candidate SOF SHA256:
`a2f7f1d1a4f76a8d37b2bd164fde2ca6d323b645d8a0c410685a25634dbd06fa`.
Build: `build/passive-activity-reviewed-20261021b/`.
Rejected predecessor: `build/passive-activity-reviewed-20261021a/`.
Full host validation `fpga-mcp-job-6rkpshtr` passes(exit0,608s), including the
paired capture simulations and six decoder fixtures. No new-test simulator
skip occurred. No persistent programming or USB/UART change occurred.

The capture was performed on an already-powered card with the FPGA-only root
link disabled. It does not characterize cold board startup or host reset.
Next extend factory configuration evidence for the seven static low pads and
correlate independent routes. Do not drive them or reinterpret static low as
ground continuity.

**CONFIRMED recovery:** exact ABI07 SOF
`8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477`
is restored READY Gen1x1,3 startup bad pages/1048573 usable,allocation result0
and PCI command0. Root link control returns to0x0040 and power policy to`auto`.
Adaptec `aacraid` and the RAID mount remain intact. Captured kernel delta has
enumeration messages and no new RAID errors. No DMA was attempted.

Durable105-file evidence archive:
`<corpus>/docs/passive-activity-20261021/`.
Manifest SHA256:
`27cb36a63b45d9a882fb90dc3264548f313c1d73e7430ef8c98b6226f77f4ab7`.
Original generated notices remain. Source snapshots and exact compilation
inputs are hashed separately; no source revision is inferred for the rollback.
[Checkpoint](checkpoints/2026-10-21-passive-activity.json).
