# QSFP management read — 2026-10-21

**2026-10-25 identity follow-up:** [the NIC DAC identification](PERIPHERAL_IDENTITY_CHECKS.md)
returns Ubiquiti Inc.,DAC-QSFP28-0.5M, revisionA3, serial<redacted-serial>.
Both checksums pass. The finite pointer reader sends no page/control/data writes;
exact ABI07 and the MSI driver are restored. This supersedes the explicit-offset
identity unknown below for the connected NIC end.

**2026-10-25 cage identification:** [NIC is QSF QSFP0; Switch is QSF QSFP1](QSFP_CAGE_MAPPING.md).
With only NIC connected, QSFP0 ACKs and QSFP1 NACKs address0x50.
This supersedes the physical-label unknown below for these printed cage labels.

**CONFIRMED on our card:** both documented QSFP management pairs acknowledge
address0x50 with the reference QSF's SCL/SDA directions. Each returns byte0x11
in a one-byte current-address read. The opposite assignment NACKs on each pair.
This resolves the workbook/QSF direction conflict for this card. Physical cage
left/right or A/B labels, module-select/reset/low-power/interrupt routes and
module identity at an explicit offset remain unverified.

| Logical pair | Measured SCL | Measured SDA | Current-address result | Reversed result |
| --- | --- | --- | --- | --- |
| QSF QSFP0 | AB24 | AC24 | ACK,0x11, no controller error | Address NACK |
| QSF QSFP1 | AA25 | AB25 | ACK,0x11, no controller error | Address NACK |

The address counter was not set or read. Do not present0x11 as an explicitly
read identifier, even though it is consistent with the expected QSFP28 cable.

## Probe contract

The [fixed controller](../hardware/qsfp_probe/rtl/qsfp_current_address_read.sv)
implements one SFF-8636 current-address transaction: START, address0x50 with
read bit set (wire byteA1), one byte, controller NACK, STOP. There is no write
address, pointer byte, data write, retry, bus-clear operation or configurable
address. The current pointer may advance, and an unknown selected byte can
have clear-on-read behavior; the cable has no active application consumer in
this isolated trial. This is not a promise of completely side-effect-free
reads. [SNIA SFF-8636 rev2.12 section5.3.5](https://members.snia.org/document/dl/26418).

The [temporary top](../hardware/qsfp_probe/rtl/qsfp_current_read_observer.sv)
preserves the broad observer's input-only pins and inherited pull states.
Only AB24/AC24/AA25/AB25 become open-drain outputs, limited to low or release,
4mA/slow, with their existing weak pull-ups. No high drive or module sideband
control is available. Monitor AW26/AV26 remains input-only with pull-ups Off.
Both the workbook and QSF identify these four pins as the two I2C pairs;
previous live sampling established high/high. This is a bounded test of their
disputed roles, not output probing of arbitrary unknown pins.

After about134ms of quiet boot, four serialized attempts run with a1ms gap:
QSFP0 QSF direction, QSFP0 reverse, QSFP1 QSF direction, QSFP1 reverse.
Nominal SCL rate is25kHz from the nominal125MHz clock, with separated data
setup and SCL transitions, synchronized pad feedback and clock-stretch waits.
Each controller has a10ms deadline. Non-idle admission, NACK, timeout,
arbitration/unexpected low, and failed STOP feedback have distinct errors.
Timeout/arbitration releases both lines without claiming successful STOP.
Completed attempts never restart without reset/reconfiguration.

Report status per attempt is16 bits:

| Bits | Meaning |
| --- | --- |
| 15/14/13/12 | Done / address ACK / STOP-sequence feedback complete / busy |
| 11:8 | 0 success;1 non-idle admission;2 address NACK;3 deadline;4 arbitration/unexpected low;5 failed STOP feedback;6 invalid state |
| 7:0 | Received data byte; interpret only with success |

STOP feedback describes the chosen controller roles and released line levels;
it does not establish the target's internal protocol state when roles are wrong.
An In-System Sources/Probes instance `QSRD` publishes a stable96-bit report:
magic0x5152, version1, completed selector4, then16-bit results3 through0.
Its one-bit source is unused and disabled, with no path into transaction logic.
Host code reads the report twice and requires identical header/version/completion.

## Validation and image review

`make qsfp-current-read-sim` runs Icarus and Verilator cases for success,
address NACK, non-idle bus, finite stretch, stuck clock/deadline, arbitration
loss and swapped wires. A target-side decoder rejects any write/unexpected
address and extra bytes. The swapped case completes no target address in
that model; it is not a universal proof about all possible target devices.
The composed test connects two targets with opposite physical orientations,
checks four serialized attempts, exact report packing, one read per target,
released outputs and no automatic retry. Only the long boot delay is skipped;
transaction/gap timings are the actual hardware defaults. All16 runs pass.
The report IP has an explicit simulation stand-in; proprietary JTAG operation
is qualified separately by the physical report read.

Final compile: `build/qsfp-current-read-reviewed-l8s2g6pi`, Quartus25.1,
eight processors,141s,599/172600ALMs,1270 registers,567 pins, no RAM, DSP,
PLL or transceiver use. All565 selected pad assignments/directions/banks/
pull states pass checks. Four bidirectional pins are the only new outputs;
A11 LED0 remains the sole push-pull application output. Dedicated JTAG TDO is
accounted for separately. Post-fit functional netlist confirms four physical
`stratixv_io_obuf` instances with `open_drain_output="true"`.
All32 timing summaries across four corners are positive. Async pad/LED paths
are intentionally outside synchronous interface timing; the static report
crosses into JTAG after completion and is checked for stability.

Two reviewed synthesis warnings remain:10036 for intentionally retained
passive input registers without fabric readers, and12241 for implicit/unused
JTAG primitive ports. The generated hub exists and the live `QSRD` read works.
The first compile's missing explicit QSFP drive/slew warning was corrected in
a fresh build before loading. Earlier fixture failures were a STOP-edge
accounting error and a Verilator testbench width warning, both corrected.

SOF SHA256:
`be1c693cadab34575bbc2a0642236ede4cb3a0c8efc1708d58162f6eadf7ab15`.
Assembler/live USERCODE: `02670DF2`. No existing combined application SOF
was changed by this standalone experiment.

## Physical capture

JTAG reports instance `{0 1 96 QSRD}` and two identical captures:

```text
51520104A200E011A200E011
```

Results0/2 areE011: done, ACK, STOP-sequence complete, no error, byte11.
Results1/3 areA200: done, address NACK, STOP-sequence complete, no data.
Eight subsequent2775-bit native samples show all four QSFP management pins
high, N7/P7 high and AW26/AV26 low. No QSFP bus remained low after the attempts.
The physical sample/checksum evidence agrees with the reviewed image.

The procedure isolates only the sole-child FPGA root and holds it isolated
during the observer load/report capture. It accepts either a verified idle
ABI07 baseline with command0/no pending transactions/fresh allocation state,
or the separately recorded inactive-link state. It has no DMA path or driver
binding operation. Exact ABI07 restoration, READY and host coexistence must
finish before claiming a completed trial. **CONFIRMED:** restoration reaches
ABI07 READY at Gen1x1, allocation result0, command0,2 bad pages/1048574 usable,
root policy `auto`, Adaptec `aacraid` and RAID mount intact. Kernel delta contains
expected endpoint enumeration/resource assignment, with no new RAID error.
Full host validation `fpga-mcp-job-o7_ha6c6` passes, exit0,559s, including the
new paired controller/composition tests. Ordinary checks do not touch hardware.

The120-file corpus at
`<corpus>/docs/qsfp-current-read-20261021/`
preserves exact source/project/SOF, reports, physical open-drain netlist,
configured-image BSDL, review/checker, raw/decoded report and pin captures,
program/restore/control/kernel logs, focused/portable validation and original
SNIA PDF with URL/hash. Manifest SHA256:
`72859314bbbf9eac79ddddbe00377ef101baf6c20ccf6f51668330c3094341fd`.
Machine-readable checkpoint (internal record, not published).

## Next useful work

Use the measured QSF directions for subsequent bounded management reads;
stop treating a swapped workbook label as grounds to change them. Add explicit
offset reads for identification/status and the selected upper-page metadata,
with documented pointer-only random-read semantics, whitelisted read ranges
and no data/page/control writes. Distinguish cable telemetry from FPGA/board
telemetry, and keep absent sensors invalid. Cages' physical labels and sideband
routes remain separate unknowns; no module-reset/low-power output is authorized
by this I2C result. The monitor bus still fails idle admission.
