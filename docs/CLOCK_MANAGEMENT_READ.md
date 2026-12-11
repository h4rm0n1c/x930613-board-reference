# Clock management read — 2026-10-21

**CONFIRMED on our card:** device0x6e responds on N7 SCL / P7 SDA. Three
pointer-zero reads return register0=`0x33` at nominal100/10/1kHz, with address
and pointer ACKs, no timeout and no unexpected final ACK. Both pins are high
afterward. This establishes the documented clock-bus transport; the register
byte is not a unique device ID or a frequency measurement.

| Phase cycles at nominal125MHz | Nominal SCL | Raw status | Register0 |
| --- | --- | --- | --- |
|625 |100kHz |`00003307` |`33` |
|6250 |10kHz |`00003307` |`33` |
|62500 |1kHz |`00003307` |`33` |

Two identical128-bit reports are`434C0103000033070000330700003307`.
Eight subsequent native samples show N7/P7 high/high and untouched monitor
AW26/AV26 low/low. Monitor routing and supplies remain unresolved.

## Timing defect and correction

The earlier reader began repeated START immediately after synchronized SCL
became high. A target-side timing check measures40ns setup in the10ns-clock
model, versus160ns required by that fixture. Frozen old RTL fails this check.
The new `RESTART_HIGH` state holds SCL high for a complete configured phase
before SDA falls. Default625 cycles supplies nominal5us at125MHz.

Twelve Icarus cases cover4/16/625-cycle timings and success plus NACK at each
transmitted byte. Four Verilator cases cover the stricter default timing and
all NACK positions. The composed three-speed observer passes both simulators,
checking DC/00/DD framing, returned bytes, final NACK, serialization and no
attempt beyond the fixed sequence. The earlier four-cycle fixture alone was
too short to distinguish the synchronizer delay from a proper setup interval.

The hardware successes after correction support this timing diagnosis. They
are not a controlled hardware A/B comparison proving it was the sole cause of
the historical NACK. The earlier failure record remains preserved.

## Transaction and hardware boundary

The [primary IDT guide, page25](https://www.renesas.com/en/document/mat/femtoclock-ng-ceramic-5x7-module-programming-guide)
specifies slave address0x6e and pointer-addressed reads with repeated START.
Each attempt is START,DC,ACK,00,ACK,repeated START,DD,ACK,one byte,controller
NACK,STOP. The pointer changes; no clock-configuration data is written.
No clock recalibration, EEPROM/flash programming or device reset occurs.

The [standalone observer](../hardware/management_probe/rtl/clock_read_observer.sv)
retains563 passive inputs with inherited bank/pull settings. Only known N7/P7
become open-drain low/release with pull-ups Off,4mA/slow; LED0/A11 is the sole
push-pull application output. Unknown pads, monitor, QSFP sidebands and USB/UART
remain undriven by the probe. A fixed read-only `CLRD` report has no control
path from its unused In-System Source.

The exact-part eight-worker compile takes133s:560/172600ALMs,1184 registers,
567 pins, no RAM/DSP/PLL/transceivers. All565 selected pads pass fitted
direction/bank/pull checks; functional netlist confirms two true open-drain
buffers. All32 timing summaries are positive; minimum slack+0.018ns. Async
pad/LED paths are excluded. This is finite lab eligibility, not production I/O,
timing or controller-recovery signoff. Two reviewed warnings concern retained
unread passive registers and implicit/unused JTAG primitive ports.

An initial project used unsupported QSF assignment `OPEN_DRAIN_OUTPUT` and
was rejected before compilation or hardware access. A fresh project removes
it; the fitted buffers still independently prove open-drain implementation.

SOF SHA256:
`c11bff4a69f6f8b779fb873cf2c75be850564b761eaee3adf5e2dbfdc1f76a2b`.
Assembler/live USERCODE:`026728EA`. Source/project hashes establish this build's
provenance; no Git revision is inferred for older saved SOFs.

## Restoration and next peripheral work

The finite trial checks unbound/BME-off/no-pending state, isolates only the
sole-child FPGA root, loads the volatile observer and captures report/pins.
Exact ABI07 restoration is mandatory. **CONFIRMED:** READY Gen1x1, allocation
result0, PCI command0, root policy`auto`, Adaptec`aacraid` and RAID mount intact.
This scan excludes4 pages /1048572 usable. Kernel delta contains enumeration
and resource assignment, with no new RAID error. No host reboot or USB change.

Full portable job`fpga-mcp-job-7bvkpjtx` passes, exit0,548s. The new composed
probe additionally passes both simulators. Checkpoint (internal record, not published)
pins the preserved source, reports, captures, primary guide and restoration.

The clock read failure is no longer a blocker. The subsequent [complete register
snapshot](CLOCK_REGISTER_SNAPSHOT.md) succeeds; no frequency change is needed.
Continue external sensor/monitor routing and unidentified sideband/control pins
in the peripheral work order (internal record, not published). Internal C/RAM work
remains parked. No auxiliary-rail or host-SMBus diagnosis is established.
