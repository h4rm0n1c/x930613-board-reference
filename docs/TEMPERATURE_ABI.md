# Read-only temperature registers — local TMP1 revision 1

**CONFIRMED in paired RTL/host simulation and bounded on-card capture.**
`temperature_registers.sv` accepts the board-clock-domain outputs of the
existing temperature frontend. The optional whole-card integration reserves
BAR0 `0x2000..0x203f` and experimental control ABI 0.10. Combined generation,
synthesis, strict constraints and four-corner routed timing pass for exact
SOF `d159894482938617421cb1a48318b6fe7ef7a051c6fc189dcd679de137ef095e`.
Ordered ABI10 capture measured 31–34 C, including before DDR qualification
and a refreshed sample after native STOP. The trial restored ABI07 afterward.
Characterized sensor accuracy is +/-8 C; longer qualification and production
thermal policy remain open. Vendor timing coverage is not fully closed.
The [integration record](ENGINEERING_2026-10-18_TEMPERATURE_INTEGRATION.md)
tracks the combined build, superseded draft map and constraint checks.
The sensor's isolated clock/CDC fit and source lifecycle evidence are in the
[temperature engineering record](ENGINEERING_2026-10-17_ON_DIE_TEMPERATURE.md).

The local aperture is 64 bytes. Reads are aligned 32-bit words, with one bus
response cycle and no waitrequest. Reserved/unaligned reads return zero.
Writes do not affect the producer, sensor, or registers. A malformed
simultaneous read/write completes with zero. All producer inputs and the bus
must use the independently running board clock; this is not a CDC block.

| Local offset | Read value |
| --- | --- |
| `00` | `0x31504d54`, `TMP1` |
| `04` | Format revision 1 |
| `08` | Monitor clock nominal Hz, default 125,000,000 |
| `0c` | Sensor clock nominal Hz, default 1,000,000; specified alternatives are 500,000/1,000,000 |
| `10` | Atomic raw code, signed Celsius and status word below |
| `14` | Wrapping conversion sequence, retained during same-sample invalidation |
| `18` | Saturating sample age in monitor cycles |
| `1c` | Saturating cumulative conversion-timeout count |
| `20` | Independent sensor-clock activity age in monitor cycles |
| `24` | Stale limit in monitor cycles, default 250,000,000 |
| `28` | Conservative capture allowance already included in sample age, default 125,000 |
| `2c–3c` | Reserved zero |

The descriptors must match the actual producer configuration. In particular,
the register block does not generate its declared sensor clock or add a capture
allowance to incoming age. The existing temperature service supplies that
conservative age; the host must not add the allowance a second time.

Word `10` packs:

| Bits | Meaning |
| --- | --- |
| 0 | Completed sample valid |
| 1 | Valid sample within the characterized −40..100°C range |
| 2 | Conversion busy |
| 3 | Current conversion timed out |
| 4 | Independent sensor-clock observer sees activity |
| 5 | Coherent capture pending |
| 6 | Capture timed out |
| 7 | Recovery requires a new conversion |
| 15:8 | Unsigned eight-bit sensor code |
| 24:16 | Signed nine-bit Celsius, raw code minus 128 |
| 31:25 | Reserved zero |

Validity is supplied by the acquisition/publication service, which handles
reset, clock loss, stale data and recovery. A reset-like `0xd5` is not evidence
of an 85°C measurement without valid completion. A fresh 101°C result remains
a valid out-of-characterized-range reading; it is not clamped or hidden.
No board power measurement or thermal shutdown policy follows from this block.

## Host capture

`scripts/temperature-status.py` supplies a pure `capture(read32, retries=4)`
function, without device mapping or a hardware CLI. The caller owns ordered
32-bit reads and excludes FPGA/common reset during the operation. It validates
the header/descriptors, brackets payload reads with sequence and atomic-word
checks, and retries when a conversion or same-sequence invalidation races the
read. The sequence counter alone cannot detect validity changes.

Incoherent reads have a finite retry bound. Reserved bits, inconsistent units,
validity/range contradictions and expired data claiming validity are errors.
Invalid data reports `temperature_c: null`, preserving raw code and diagnostics.
The specified ±8°C accuracy is reported only for valid, characterized-range
samples; it is not a calibration result on this card. Age is an observation
during the bounded read interval, not a frozen timestamp or external clock
calibration. Session/reset generation remains a whole-card integration concern.

`make temperature-registers-sim` checks the bus in Icarus and Verilator, then
decodes each simulator's actual register capture with the host function.
`tests/test-temperature-status.py` additionally checks negative/hot/invalid
results, same-sequence invalidation, conversion races, malformed descriptors,
corruption and bounded retries. Ordinary `make check` includes both paths;
neither programs hardware.

## Optional whole-card integration

`CATAPULT_TEMPERATURE=1` enables the composed `temperature_peripheral` in the
composite build script. The option defaults off. It generates the exact-part
1-MHz sensor IP, adds its QIP and clock/CDC constraints, and routes only the
PCIe BAR0 master to the 64-byte slave. Stock DMA masters do not reach it.
The board-clock peripheral has a configuration-time reset independent of
PERST; Qsys supplies the PCIe-to-board clock crossing. Generated crossing/reset
behavior and final clock resources still require implementation review.

Control ABI 0.10 declares an 16384-byte aperture and a type-5/interface-0.1
telemetry record at `0x140`: window `0x00402000`. The other interface selection
(no QSFP, reset-held CSR or native raw-PMA) remains explicit in its own records.
The presence bit means the service exists. Valid/ready follow a two-stage
PCIe-domain synchronizer of local sample validity; this is advisory discovery,
not a coherent temperature sample or thermal control. Units, range and validity
must still come from the local ordered capture. No threshold or shutdown
policy is implemented by this option.

`read-platform-control.py` exposes `capture_temperature(read32)`, which checks
the ABI and exact directory before reading the local service, then applies the
existing bounded coherent-capture decoder. It supplies no hardware mapping.
The native lab transport now separately supports the exact ABI 0.10 directory
and 16-KiB aperture, with a distinct read-only C allowlist for this block.
`native-qsfp.py --operation temperature` remains plan-only unless explicitly
activated, and requires the same reviewed-image/root/ownership admission as
other lab operations. Twenty-two fake-device native/temperature tests cover
read-only capture, directory/aperture rejection, coexistence and exact cleanup.
No physical temperature capture has occurred. DMA helpers remain restricted
to their previously reviewed images; this does not admit ABI 0.10 DMA.

`make temperature-peripheral-sim` composes the actual divider, acquisition,
mailbox, watchdog and registers around a test-only conversion handshake model.
It passes Icarus and Verilator for completed positive/negative readings,
write immunity, timeout invalidation/history and common reset. Each simulator's
actual negative-temperature bus capture passes the whole-card directory and
local host decoder. Service intervals are shortened in this fixture; the
physical divide-by-125 and 125:1 age conversion stay unchanged. This is not an
analog sensor model or a card reading. Ordinary portable checks include it.

Temperature-only operation does not require a native QSFP capability and does
not read its register windows or monitor. A dedicated fake-device case removes
QSFP descriptors, poisons the native window and rejects any native read/write,
while the ordered TMP1 capture still succeeds. This keeps telemetry usable in
an image with no QSFP implementation.
