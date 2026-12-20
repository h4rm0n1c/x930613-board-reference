# Board telemetry service

2026-10-22. Reusable source for the measured AW26/AV26 management segment.
[Discovery evidence](DIRECT_SLOT_FPGA_MANAGEMENT.md) is separate from this new
service's verification. The installed working application remains ABI0.7;
this service has no whole-card capability entry or assigned PCIe BAR window yet.

## Scope and evidence

**CONFIRMED on our card:** host and finite FPGA readers reach TMP4110x4c and
INA219-compatible0x41. Host SMBus word reads from TMP41100/01 also work, giving
30.5°C local and33.625°C remote in that sample. Device identity55/12,
config00/rate08. No configuration write or alarm/status-register read occurred.
Remote diode route/fault qualification remains UNKNOWN. The user visually
confirms R416 marked R001 with traces from both ends to U38: the nominal
shunt resistance is1mΩ ([marking evidence](BOARD_COMPONENT_MARKINGS.md)).

TI TMP411 datasheet SBOS383E section8.3 specifies a coherent two-byte temperature
read from00 or01. This avoids dependence on a separate high/low read pair
remaining adjacent to other host activity. Section8.8 maps rate codes07..0F
to8 conversions/s; the legacy maximum conversion time is125ms. A one-second
startup guard precedes requests. This is not a measured cold-start acceptance
test or proof of analog sensor health. Primary source:
[TI TMP411](https://www.ti.com/lit/ds/symlink/tmp411.pdf), locally preserved at
`<corpus>/docs/u5-monitor-20261021/tmp411.pdf`.
The online fetch timed out during this pass; the cached primary document was used.

**CONFIRMED in simulation:** the new shared reader, publisher, local registers,
host decoder and finite lab wrapper pass composed Icarus/Verilator tests.
**CONFIRMED on our card:** the fresh service image completes one batch and
publishes through its real BRD1 registers: identity55/12, local31°C,
remote33.1875°C/unqualified, bus12.196V, shunt400uV, config399F/calibration0,
no overflow, error_count0 and both group sequences1. Both immutable debug halves
repeat identically. All four sampled management/clock inputs are high in8/8
samples. Exact ABI07 is restored READY at Gen1x8, command0, with4 bad and1,048,572
usable pages; allocator0, original root policy, at24 binding and RAID are restored.
The kernel delta contains no new PCIe error. Full portable `SIM_JOBS=8 make check` passes.

The eight-worker compile succeeds in155.74s:1,236/172,600 ALMs,2,496 registers,
no RAM/DSP/transceivers. All32 timing summaries are positive;565 pad/bank/pull
checks and two actual open-drain buffers at4mA/slow pass. Only the known LED
is an ordinary push-pull output. The five compile warnings are four unread
passive/unused objects and the two debug primitives' connectivity warning;
only reserved JTAG I/O paths remain unconstrained. All compiled inputs match
recorded hashes, including the already-present Quartus version annotation.

SOF SHA256: `24bde5c7304d2f7137ccea727539aaa8da58d05d2e946430668dbcd2de6a3ba8`.
USERCODE027CA0B7. This is isolated producer evidence, not whole-card PCIe mapping.

## Read transport

The [2026-10-25 host limit capture](TMP411_LIMITS.md) identifies85°C high/THERM
setpoints and10°C hysteresis. These are sensor settings, not qualified board
limits. Host-only reads left the shared service's source and whitelist unchanged.

**2026-10-25 status follow-up:** [three TMP411 status samples](PERIPHERAL_IDENTITY_CHECKS.md)
show no OPEN or temperature alarm indication. Remote location and absolute
accuracy remain unknown; BRD1 remote qualification stays false. The reusable
reader now has an explicit `QSFP_IDENTITY_ONLY=1` profile for the separate
finite cable observer. The default sensor whitelist below is unchanged and
does not read clear-on-read TMP411 status or QSFP addresses.

[board_sensor_read.sv](../hardware/platform/rtl/board_sensor_read.sv) accepts one
ready/valid request, captures its fields and retains one response until accepted.
The caller supplies a stable board clock and the segment lease/ownership policy.
Inputs are synchronized; physical pads remain outside this module.

| Target | Allowed format | Allowed pointers |
| --- | --- | --- |
| TMP4110x4c | One byte | FE,FF,03,04,00,15,01,10 |
| TMP4110x4c | Two bytes, MSB first | 00,01 |
| INA219-compatible0x41 | Two bytes, MSB first | 00,01,02,05 |

Other requests complete as denied without START. There is no data-write,
EEPROM, clock-control, bus-clear or automatic retry operation. A complete quiet
phase is required before START. Stretching is bounded by a total transaction
deadline. Released transmitted bits detect arbitration loss; loss releases both
lines without forcing STOP. Shared byte clocks may shorten high/extend low in
the model. Full SMBus compliance and live concurrent-host acceptance remain open.

Default nominal bit rate is10kHz; phase6250 and deadline12,500,000 board cycles
at125MHz give50us phases and a100ms deadline. Returned word bytes use device
MSB-first order, independent of Linux SMBus word-endian conventions. Failed
responses contain zero data; completed successful responses include a verified
released STOP. No caller may use data before response_valid.

Errors:0 success,1 denied,2 idle deadline,3 active deadline,4 arbitration or
unexpected low,5 address/pointer NACK,6 STOP not released. Publisher error8 is
an unrecognized temperature identity;7 is reserved.

## Publication and ownership

[board_telemetry_service.sv](../hardware/platform/rtl/board_telemetry_service.sv)
reads a ten-transaction batch: TMP411FE/FF/03/04 bytes,00/01 words, then
INA219-compatible00/01/02/05 words. Manufacturer55/device12 gate temperature
reads. A temperature error skips the remainder of that group and still tries
voltage/shunt acquisition. A monitor error leaves temperature independent.

Each group publishes atomically, with a wrapping sequence and saturating age.
Age measures read completion, not the ADC conversion instant. Sequences advance
on complete read batches even if the configuration prevents qualified validity.
Failed refresh invalidates that group and retains its prior data/sequence.
Last error is sticky; cumulative errors saturate. Only board reset clears them.
Poll delay is one second after batch completion; stale limit is two seconds.
Different channels/groups need not represent simultaneous analog measurements.

Temperatures are signed16-bit Q4 Celsius, already normalized for standard or
extended mode. Local validity requires recognized identity, awake mode and the
qualified8Hz rate range. Remote data remains explicitly unqualified. Voltage
validity requires both-channel continuous mode and conversion-ready. Raw shunt
units are10uV; bus units are4mV per raw bit above bit2. Overflow/config/calibration
are retained. Confirmed R416=1mΩ gives10mA per signed shunt count.
The user confirms that the board's power-reading scale was engineered for direct
Ohm's-law conversion through R416. BRD1 therefore reports current as
`Vshunt / 1 mΩ` and monitored-rail power as `Vbus * current`. The saved
400µV/12.196V sample gives0.400A and4.8784W. A zero INA219 calibration register
does not invalidate this path: the decoder uses the measured shunt and bus
voltage registers, not the INA219 current/power registers that require
calibration. The FPGA reader performs no calibration/configuration write
([TI INA219 datasheet, section8.5.3](https://www.ti.com/lit/ds/symlink/ina219.pdf)).
Overflow suppresses the derived values. This is the confirmed U38 monitored-rail
reading; whether U38 covers total-card input remains unknown.

`enable` is a caller-owned lease, not electrical proof that the host is idle.
Withdrawing it invalidates both groups, drains at most the current transaction,
and starts no further reads. A failure during that drain remains in error history.
`batch_done` pulses after both groups have been attempted, including failure.
The integration must keep reset independent of PERST and must establish an
idle, exclusively leased segment and its bias before enabling. Quiet-line
preflight/arbitration detection is not a complete external START/STOP ownership
tracker or permission for uncoordinated host traffic. The current isolated trial temporarily
unbinds/rebinds the automatic at24/SPD client. That is not a permanent host policy
or a qualification for multiple cards sharing identical target addresses.

## Read-only BRD1 local interface

[board_telemetry_peripheral.sv](../hardware/platform/rtl/board_telemetry_peripheral.sv)
composes the real reader/publisher and
[register bank](../hardware/platform/rtl/board_telemetry_registers.sv).
All use the board clock. It is not a CDC bridge. The64-byte local interface
returns aligned32-bit reads in one response cycle, never waits, ignores writes,
and returns zero for unaligned or simultaneous read/write operations.

| Offset | Value |
| --- | --- |
| 00 | Magic0x31445242, BRD1 |
| 04 | Format revision1 |
| 08 | Nominal board clock Hz |
| 0C | Status below |
| 10 | Remote Q4 upper16, local Q4 lower16 |
| 14,18 | Temperature sequence, age cycles |
| 1C | Device, manufacturer, rate, config bytes, high to low |
| 20 | Signed shunt raw upper16, bus raw lower16 |
| 24,28 | Monitor sequence, age cycles |
| 2C | Calibration upper16, monitor config lower16 |
| 30 | Saturating error count |
| 34,38,3C | Stale limit, startup guard, poll delay in cycles |

Status bits0/1 are local-temperature/voltage validity,2 remote qualification
(always0 here),3 lease,4 batch busy,5 monitor overflow,6 temperature shutdown,
7 extended mode,11:8 last error. Higher bits are zero. Observed identity bytes
retain the last successful individual identity reads; an invalid group is not
an identity-qualified snapshot. Retained values do not become valid on reset.

decode-board-telemetry.py (not published) decodes saved
local images and accepts an ordered read32 callback for bounded capture. It
checks header, descriptors, sequence/status stability and validity consistency.
The caller excludes reset and supplies ordered, bounded reads through a proven
local transport/window. There
is no MMIO/device-opening code or guessed BAR offset. Unqualified remote data
is separate from qualified temperature; current/watts stay unavailable.

## Lab wrapper and verification

[board_telemetry_observer.sv](../hardware/management_probe/rtl/board_telemetry_observer.sv)
waits for one batch, reads all16 real local registers, freezes them and withdraws
the lease before a second batch. Two read-only debug probes BRT0/BRT1 each hold
288bits: common32-bit header42540101 plus256 data bits. This respects the vendor
511-bit limit. The initial544-bit version failed elaboration and was never loaded.
Both halves must repeat identically and pass their completion headers before
reassembly. The whole-card application build is unchanged.

`make board-telemetry-sim` uses eight compilation workers by default and never
contacts hardware. Eighteen transport scenarios cover framing, repeated
requests, sensitive-address rejection, response backpressure, stretching,
shared-clock timing, arbitration, NACK, deadlines, STOP failure and reset.
The actual composed service covers signed/extended values, identity rejection,
group failures, shutdown/slow rates, stale data and lease drain/recovery.
Register and observer tests traverse actual wire transactions; host fixtures
come from both simulators. The full portable suite includes these checks. An unchanged28-slot regression
exposed a Verilator parallel-frontend CPU spin. Its runner and this new runner
now use one frontend worker and retain eight C++ build workers; the focused
retry passes. This is a tooling mitigation, not an FPGA or driver reset.

Evidence staging: `build/board-telemetry-service-20261022/` and
`build/board-telemetry-reviewed-20261022b/`. Durable archive:
`<corpus>/docs/board-telemetry-service-20261022/`.
It includes source/build hashes, both failed and final validation records,
actual captures, source, fitted reports and the exact SOF with a verified manifest. Whole-card Qsys/CSR integration, host ownership policy, FRU service,
U9 block-read service and production thermal policy remain separate open work.
