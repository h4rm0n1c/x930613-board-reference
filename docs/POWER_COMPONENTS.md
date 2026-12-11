# Power component identification

2026-10-22. User inspection plus vendor documents. No hardware access.

| Board reference | User report | Vendor-supported identification |
| --- | --- | --- |
|PU10, PU15, PU16|EN2342QI, named as a group|**CONFIRMED reported identity:** Enpirion 4-A buck converter with integrated inductor.|
|PU8|`3105XXHC1547`|**CONFIRMED raw marking/vendor match:** `3105` identifies ER3105DI, a 500-mA wide-input synchronous buck.|
|PU13|`Y1602AV548224`|**CONFIRMED raw marking/vendor match:** `Y1602A` identifies EY1602SI-ADJ, an adjustable 50-mA linear regulator.|

The [Intel marking specification](https://docs.altera.com/api/khub/documents/XnsyKxXLQCCNscXc5s~RZw/content)
explicitly supplies the 3105/Y1602A matches. This corrects the community BOM's
PU8 `ER2105DI` entry to **ER3105DI** for this card. The remaining characters
are retained exactly as supplied; their line grouping and individual lot/date
fields have not been established.

## October27 ownership audit

The reset/power map (internal record, not published) adds a separate external
protection branch: both community BOMs identify PU12 as ES1010SI. Its vendor
sheet is now archived. Installed identity and wiring remain unqualified.
The Pikes BOM also identifies candidate EC7100 control and a U65 dual-MOSFET
power stage; these are related-board leads, not a new identification of our U65.
No power-enable or rail measurement was performed. PU17's community70H marking
has both regulator and reset/watchdog primary-table interpretations.

## Useful hardware implications

**CONFIRMED vendor interfaces:** EN2342QI exposes enable and power-OK signals;
its output voltage uses external feedback components. ER3105DI also has EN,
POK and analog configuration pins. EY1602SI-ADJ provides enable and adjustable
feedback. These are hardware-controlled regulators, with no I2C/PMBus register
or telemetry interface defined in their pinouts. EN2342QI switching-clock
synchronization is not a serial management bus.

The three devices' rated currents do not reveal actual board consumption.
Identity alone does not establish a 3.3-V,2.5-V,DDR or FPGA-core rail. A regulator
intended for always-on applications is not proof that its particular output
supplies U74, FRU, sensors or USB on this PCB.

**UNKNOWN on our card:** output voltages, rail destinations, enables, POK
connections and startup sequencing. **INFERRED next evidence:** correlate these
parts with the factory control inputs, existing photographs and any recovered
power-tree source. No enable toggle or voltage change follows from the IDs.
U38 remains the identified current-monitor candidate; these regulators do not
add several new software-readable power sensors.

## Sources and preservation

- [EN2342QI vendor datasheet, Rev G](https://docs.altera.com/api/khub/documents/5rIgrt2HE~X09LvID7fqDQ/content).
- [ER3105DI vendor-authored Rev B datasheet, mirrored text](https://dtsheet.com/doc/1428721/er3105di).
- [EY1602 vendor datasheet](https://docs.altera.com/api/khub/documents/Az36P6pN~niIx7w0AIEsBA/content).

Archive `<corpus>/docs/power-parts-20261022/` retains
unmodified EN2342QI/EY1602 PDFs, the Intel marking specification, derived text,
source URLs and hashes. The saved EY1602 datasheet is Rev B from a distributor;
its older marking table uses1602AS. The separate Intel marking specification
explicitly resolves the reported Y1602A code. No local ER3105DI PDF was acquired;
its vendor-authored mirrored text was inspected online. Original notices remain.
