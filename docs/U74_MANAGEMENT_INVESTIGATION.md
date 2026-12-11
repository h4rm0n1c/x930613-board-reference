# U74 and management routing — 2026-10-18

Scope: original datasheet, existing measurements, community source/issues and
selected newly located source material. No electrical probing, bus transactions,
programming, jumper movement or USB configuration changes.

## Evidence separation

**CONFIRMED by user's inspection:** U74 has8 leads and a P617A marking;
pin1 was identified at the upper left. Pin5 reaches an unpopulated resistor
footprint; a prior meter test found no connection to ground. Those observations
do not establish rail voltage, powered enable state or the other pad's net.
The user reported a connection toward JP1; individual pin/net continuity is
still **UNKNOWN**. The user can examine the spare board, not hand-probe the
running card.

**CONFIRMED vendor identity match:** NXP's ordering table maps P617A to
PCA9617ADP in the leaded TSSOP8/MSOP8 package. This is a bidirectional I2C
level-translating repeater with no address/register interface. It is not a
sensor or programmable expander. The pin functions below follow the leaded
package, not the differently numbered HWSON package.
[NXP datasheet, rev1.1](https://www.nxp.com/docs/en/data-sheet/PCA9617A.pdf).

| Lead | Function | Actual board net |
| --- | --- | --- |
| 1 | VCC(A) | UNKNOWN |
| 2 | SCLA | UNKNOWN |
| 3 | SDAA | UNKNOWN |
| 4 | Ground | Not newly measured |
| 5 | Enable | Empty footprint observed; JP1 relationship unverified |
| 6 | SDAB | UNKNOWN |
| 7 | SCLB | UNKNOWN |
| 8 | VCC(B) | UNKNOWN |

EN has an internal pull-up to VCC(B). Missing external loading therefore does
not prove disabled operation. Outputs remain disabled below the supply
thresholds; bus I/O is high impedance when unpowered. PortB low levels have
a static offset, unlike portA. The datasheet requires enable changes only
while the bus is idle. These vendor facts are not measurements of this board.

## What the known pad readings do and do not establish

The [card dossier](CARD_DOSSIER.md) records monitor AW26/AV26 low/low and
clock N7/P7 high/high on our FPGA-side input sampler. Successful monitor data
has not been obtained. The following remain competing explanations rather
than diagnoses: missing/wrong pull-up rail, an external device holding a line,
powered-state differences, or a route different from the assumed monitor bus.

**INFERRED:** simply disabling a high-impedance repeater would not itself
actively clamp both lines low. Pull-ups and the connected devices still decide
the voltage. A digital low sample cannot identify a short, absent pull-up,
offset voltage or the responsible component. No recovered evidence yet places
U74 specifically between the FPGA and U38, the clock, JP1 or another controller.

Because U74 has no software address, searching for a U74 register driver cannot
solve that route. The factory configuration could reveal an FPGA-driven enable
or pad behavior if a trustworthy pad-routing model exists; the DLL could reveal
policy only if the route is software-controlled. Neither substitutes for the
physical net map.

## Bounded new source pass

- Re-read the Storey Peak community BOM and current issue list. Its U74 entry
  calls it P617A/no address, and JP1 remains 'jumpers - but for what?'. The two
  returned issues concern U38 identification and flash extraction, not U74.
  [Community BOM](https://github.com/ruurdk/storey-peak/blob/main/BOM.md).
- SearXNG GitHub search returned five repository candidates, including
  [Taurus-ZSZ/storey_peak_proj](https://github.com/Taurus-ZSZ/storey_peak_proj/tree/6c7a5d360fef1bcdb21c0e0e7993c402ed78bbb3/01_proj/04_iic).
  Its I2C example reports24 IDT bytes and uses the Altera repeated-start API;
  top RTL explicitly drives SCL/SDA only low or high impedance. There is no
  U74-enable net in the inspected top. This is **COMMUNITY-CONFIRMED reported
  behavior on another card**, not a measured remedy for our earlier NACK.
  Its software selects standard-mode configuration while requesting400kHz;
  do not copy that mismatch as a validated operating setting.
- [aignacio/storey-peak-fpga](https://github.com/aignacio/storey-peak-fpga/tree/4ac4dbb691c19caa630cf6933b0895e4a922e436)
  supplies a community technical-reference site derived from known BOM/QSF
  material. The inspected README/index adds no U74/JP1 electrical net map.
  Its interface assertions are not primary physical measurements.
- A SearXNG DuckDuckGo routing query received CAPTCHA; it was stopped without
  retries. Native web lookup obtained the original NXP datasheet. No new
  schematic or independently verified U74 route was acquired in this pass.

Original artifacts, full selected URLs/revisions and search responses:
`<corpus>/docs/u74-management-20261018/`.
New source excerpts retain their notices. No old Quartus project was installed,
built or loaded. Repository trees were inventoried; only selected files fetched.

## Practical next evidence

The decisive missing artifact is an unpowered net map of the spare card:
U74's four bus pins, both supply pins, EN, both resistor-footprint pads and
each JP1 pin. `u74-continuity-worksheet.csv` provides the unfilled record.
It deliberately contains no invented continuity values or supply voltages.
Direct visible trace/low-resistance continuity needs distinction from paths
through resistors or semiconductor junctions. Preserve jumper positions and
component population; do not bridge the empty footprint or apply voltage.

No new user measurement is required to continue independent firmware work.
If that map becomes available, compare bus endpoints against the verified FPGA
pin map and fitted monitor/clock pins. Then design a bounded input-only capture
or documented identity read for the actual bus. The previously low monitor
pair remains input-only until the electrical path is understood.

Other useful board-level targets remain U5 temperature sensor, U38 current
monitor and U16 FRU EEPROM, each gated by its actual routing and fitted part.
U75 is identified by the community as a USB mux and stays outside active
experiments because it may affect our preserved USB/JTAG access.

## Subsequent clock evidence — 2026-10-21

**CONFIRMED:** the known N7/P7 bus now supplies all24 clock registers after
correcting repeated-START setup timing. Four identical presets decode
consistently with the nominal644.53125-MHz QSFP reference;
[full record](CLOCK_REGISTER_SNAPSHOT.md). AW26/AV26 still read low in all8
post-attempt samples and remained input-only. Clock transport success adds no
U74 net identity, monitor-supply diagnosis or safe monitor transaction route.

## Subsequent documented pull-up trial — 2026-10-21

The U5-targeted observer (internal record, not published) enables the workbook/reference
weak pulls on AW26/AV26. Actual fit and open-drain implementation pass review,
but both pads remain low and the reader aborts before any START/address.
Same-bank QSFP inputs remain high. This closes the weak-pull-up-only experiment;
it identifies no U74 endpoint or enable signal. Exact ABI07/RAID are restored.
