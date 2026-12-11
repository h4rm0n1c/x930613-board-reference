# Temperature, power, and management

CONFIRMED on this card: host SMBus and bounded FPGA readers reach the shared monitor segment.
The mining riser omitted SMBus contacts; the full motherboard slot supplies that path.
PCIe lane width and SMBus continuity are separate requirements.
An x1 adapter must carry the SMBus contacts and provide suitable bias.
The old low-pad captures describe the riser setup, not a permanently inaccessible bus.

## Routes and identified devices

All addresses below are seven-bit I2C addresses.

| Route | SCL / SDA | Target | Measured result |
| --- | --- | --- | --- |
| Shared monitor/FRU | AW26 / AV26 | U5, `0x4c` | TMP411A; manufacturer/device `55/12` |
| Shared monitor/FRU | AW26 / AV26 | U38, `0x41` | INA219-compatible config, shunt, bus and calibration registers |
| Shared monitor/FRU | AW26 / AV26 | U16, `0x51` | Checksum-valid Storey Peak FRU |
| Shared monitor/FRU | AW26 / AV26 | U9, `0x6a` | PI6CEQ20200 indexed block response; device ID `06` |
| Programmable clock | N7 / P7 | `0x6e` | Registers 0 through 23 read successfully |
| NIC module | AB24 / AC24 | `0x50` | Identity and checksums read |
| Switch module | AA25 / AB25 | `0x50` | ACK with DAC installed; NACK with cage empty |

## Bus numbering

Three sources number the same physical I2C pairs differently.
Use package pins as the identity.

| Pins | QSF name | LiteX bus | Workbook name |
| --- | --- | --- | --- |
| N7 / P7 | `I2C_IDT` | 0 | `i2c1` |
| AB24 / AC24 | `I2C_QSFP0` | 1 | separate A/B labels |
| AA25 / AB25 | `I2C_QSFP1` | 2 | separate A/B labels |
| AW26 / AV26 | `I2C_MON` | 3 | `i2c0` |

The LiteX numbering is COMMUNITY-CONFIRMED from another card.

## Cage presence routing

CONFIRMED from 13 saved scans of our card: emptying the Switch cage changed no FPGA user pad.
Switch-cage module presence therefore does not reach an FPGA user pad.
QSFP reset, low-power, select and interrupt routing remain UNKNOWN.
TMP411 alert routing also remains UNKNOWN.
Evidence: [current pin register](../docs/PIN_MAP.md).

Linux I801 and the FPGA share the monitor segment.
Coordinate ownership before either master operates.
Adapter numbers are boot-specific, not permanent device identities.
A Linux `at24` client named SPD does not establish the EEPROM's actual format or address width.
Do not use FORCE to bypass ownership.

## Temperature

CONFIRMED on this card: on-die reads operate with validity, age and watchdog reporting.
TMP411 coherent two-byte reads also operate.
Normalize its standard or extended format before publishing Celsius.
Three status samples returned `0x80`: BUSY set, with OPEN and comparator alarms clear.
The remote diode's physical location and absolute accuracy remain UNKNOWN.
A clear OPEN bit does not qualify every possible sensor fault.

| Saved TMP411 setting | Local | Remote |
| --- | --- | --- |
| High limit | 85 degrees Celsius | 85 degrees Celsius |
| Low limit | 0 degrees Celsius | 0 degrees Celsius |
| THERM limit | 85 degrees Celsius | 85 degrees Celsius |
| Hysteresis | 10 degrees Celsius | 10 degrees Celsius |

ALERT is unmasked in interrupt mode, with a one-measurement filter.
The captured N-factor correction is zero.
These are observed settings, not qualified safe board limits.
Reading TMP411 status clears inactive latched alarm flags.
Preserve the first status before subsequent reads.
Do not add continuous status polling without reviewing alarm ownership.

## Monitored rail

The user visually identified R416 as R001 and traced both ends toward U38.
Its nominal resistance is 1 milliohm.
The reader uses shunt and bus voltage, not the calibration-dependent current/power registers.

| Conversion | Rule |
| --- | --- |
| Shunt voltage | Signed register count times 10 microvolts |
| Bus voltage | Register bits above bit 2 times 4 millivolts |
| Current | Shunt voltage divided by 0.001 ohm |
| Monitored-rail power | Bus voltage times current |

A saved 400-microvolt and 12.196-volt sample gives 0.400 amperes and 4.8784 watts.
INA219 calibration was zero; this does not invalidate the direct Ohm's-law calculation.
Overflow or invalid acquisition suppresses derived values.
Whether this monitor covers total-card input remains UNKNOWN.
Do not label monitored-rail power as total-card power.

## Clock buffer and repeater

U9 is visually identified as PI6CEQ20200, a PCIe reference-clock buffer.
Its indexed block read returns a count byte before register data.
Count 5 and data `ff00000006` were captured.
Defined register-0 fields retain pin control, PLL enable and high bandwidth.
It is not a data-lane retimer.
Its complete output and enable routing remains UNKNOWN.

The user identified U74's marking as P617A, matching PCA9617ADP.
It is an I2C repeater, not an addressable sensor.
Its enable is pin 5 with an internal pull-up to VCCB.
The complete U74 and JP1 routes remain UNKNOWN.

## Service integration

The BRD1 reader/publisher passes simulation and one finite on-card batch.
It has no assigned whole-card PCIe BAR window.
Read its [local interface](24-board-telemetry.md) before integration.
Remote temperature remains explicitly unqualified.
Applications must reject stale or invalid data and preserve independent channel errors.
A quiet bus and arbitration detection do not replace an exclusive segment lease.

Evidence: [October 26 register](../evidence/2026-10-26/findings.json).
