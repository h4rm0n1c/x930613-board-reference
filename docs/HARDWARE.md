# Board evidence

For current card-specific results that public documentation does not cover,
read [solved mysteries](SOLVED_MYSTERIES.md). This file preserves an earlier
pre-probe source summary; its old UNKNOWN entries are superseded when they
conflict with the measured answer sheet.

Source: historical record §§2,6,9,10 (internal record, not published).
Evidence hierarchy: our card measurements → captured host/card logs → recovered
board constraints → vendor documentation → community reports → inference.
Current measurements are summarized in [STATUS](../VALIDATION.md); earlier probe
states below are explicitly historical.

| Item | Value | Evidence/status |
| --- | --- | --- |
| Physical identity | Microsoft X930613-001; HP 861309-001 Rev B | CONFIRMED identity recorded in bring-up notes; no new visual inspection |
| Family | Catapult v2 / Storey Peak; Stratix V GS | CONFIRMED recorded identity and TAP family |
| JTAG | onboard FT232H, USB 0403:6014; ID 029070DD | CONFIRMED host/card scans in historical record |
| Public device target | 5SGSMD5K1F40C1 | Recovered reference QSF target; exact custom package/marking equivalence UNVERIFIED |
| DDR3L | nine x8 4-Gbit devices; installed markings H5TC4G83BFR-PBA; 72-bit physical / 64+ECC | User visually confirmed the Hynix PBA parts and U54's presence. **CONFIRMED:** calibration, full-capacity startup qualification/bad-page exclusion and bounded allocator-owned PCIe payload trials; usable data capacity is 4 GiB before page exclusion. Physical fault cause and production runtime health remain open. The U54-to-DQ route is COMMUNITY-CONFIRMED, not directly traced on our PCB. See [current evidence](../VALIDATION.md). |
| Configuration flash | 256-Mbit (32-MiB) QSPI NOR; user-confirmed marking `25Q256A 83E40` | **CONFIRMED:** two identical complete32-MiB readbacks and both image-stream CRC checks; complete order-code suffix and persistent recovery remain UNKNOWN. [Readback evidence](ENGINEERING_2026-10-18_FLASH_READBACK.md). |
| Network | two QSFP+ cages, four lanes each | **CONFIRMED:** all eight raw 10.3125-Gbit/s DAC paths, both directions simultaneously, zero errors/lost locks in the bounded 30-second test. Packet PCS/MAC operation and bonded 40GbE remain UNVERIFIED; physical left/right cage labels and module controls UNKNOWN. See [current evidence](../VALIDATION.md). |
| Clocks | 125-MHz board-clock and 644.53125-MHz QSFP-reference design settings | **CONFIRMED:** functioning board services and raw QSFP traffic at nominal 10.3125 Gbit/s per lane. Absolute clock accuracy is not independently calibrated; clock-generator address0x6e register0 reads `0x33` at three nominal bus rates ([record](CLOCK_MANAGEMENT_READ.md)). The [full24-register snapshot](CLOCK_REGISTER_SNAPSHOT.md) now decodes identical presets consistent with nominal644.53125MHz. Exact identity and reprogramming remain UNVERIFIED. |
| PCIe | physical x16, two x8 hard-IP groups | **CONFIRMED:** PCIe1 x8-capable HIP negotiates Gen2 x1 through the user-confirmed edge-lane-0 riser, with bounded control and exact-image DDR payload trials. PCIe2 is intentionally absent. Consumer-quality DMA/recovery and broader host/width qualification remain open. See [current evidence](../VALIDATION.md) and [configuration audit](ENGINEERING_2026-10-17_PCIE_CONFIGURATION_AUDIT.md). |
| Management | on-die temperature plus external I2C candidates | **CONFIRMED:** ordered on-die temperature reads and refresh. User visually confirms U5 `T411A`, U38 `A219` and U16 `4128BWP`; part interpretation (internal record, not published). I2C routing, live identity responses, rail/power readings and ownership remain UNKNOWN. |

The community lane-group interpretation comes from the [recovered Storey Peak LiteX
platform pinout](https://github.com/litex-hub/litex-boards/blob/master/litex_boards/platforms/microsoft_storey_peak.py),
which identifies connector 0 as the first x8 half and marks it hardware-verified.
The recovered lane names changed across community revisions; the later physical
edge-lane-0 riser trial resolves x1 connectivity for our selected PCIe1 group.
It does not trace every connector lane or qualify every width/host. See
[validation](../VALIDATION.md) for earlier tests and [STATUS](../VALIDATION.md) for the
latest exact-image evidence and remaining limits.

## Historical dual-HIP probe (superseded live state)

The recovered Storey Peak LiteX platform maps PCIe1 (`AV2`) to edge lanes 0–7 and PCIe2 (`AV38`) to lanes 8–15 (community evidence, not a measurement). Upstream commit [`e29f06a4`](https://github.com/j-marjanovic/pp-sp-reference-design/commit/e29f06a453d3b7f9638e1034524396cdbaeda98d) records the naming change: older single-core constraints put `PCIE1` data/clock on the second block, then the dual-core design made PCIe1 the first block and PCIe2 the second. The earlier x1 success on AV38 was therefore not an edge-lane-0 test. The then-loaded dual-x8 probe in J7B1 advertises x8 on PCIe1; the endpoint and root port negotiate x2 Gen1. JTAG reports PCIe1 RX signal-detect/CDR-lock mask `0xC0` (HIP lanes 6–7), lane activity `0x2`, and PCIe2 no active lanes; PCIe1 BAR0 reads back `0x0000c0c0`. The Adaptec remains x8 on its separate root port. Intel's Stratix V guide documents lane reversal for an x8 HIP downshifted to x1/x2; its x2 lane mapping matches the observed `0xC0` mask. That probe predated the later successful edge-lane-0-only riser trial.

Pikes Peak is the related OCS tray-mezzanine board. Shared reverse-engineering is
valuable, but connector/layout/revision differences must be checked. Do not select
an arbitrary public part based on the shared IDCODE alone.

Community BOM candidates include H5TC4G83BFR-PBA DDR3L, IDT/Renesas 8N4Q001 clock,
INA219 telemetry, PI6CEQ200 clock buffer, serial EEPROM and temperature sensor.
Exact markings and wiring require checking our revision. Canonical board collection:
https://github.com/ruurdk/storey-peak (BOM.md); pin/design sources are recorded in
[PROVENANCE](../PROVENANCE.md). A successful compile proves no electrical pin mapping.

## Remaining board unknowns versus unfinished engineering

- **CONFIRMED:** two complete matching32-MiB backups of our configuration NOR.
  **UNKNOWN:** exact fitted flash suffix, boot-image selection and persistent
  recovery, application-owned persistent regions, and EEPROM/FRU ownership.
  Community dumps remain distinct from our backups.
- **UNKNOWN:** external sensor/rail-monitor identity and routing, what each
  possible power reading would cover, clock-generator readout, and why the
  monitor bus pads sampled low. On-die temperature works independently.
- **UNKNOWN:** QSFP module-control/management routing, physical cage labels,
  and remaining GPIO/header routes, including any fabric UART path. Preserve
  FT232H/JTAG; successful serial DAC traffic does not identify these nets.
- **UNKNOWN:** the cause of the observed idle PCIe link loss, and the physical
  cause/long-term stability of DDR failing locations and scan-to-scan variation.
  Recovery and page exclusion work in bounded trials; neither diagnoses the
  underlying cause or establishes lifetime reliability.
- **UNVERIFIED:** packet traffic through the new hard BASE-R PCS, bonded
  40GbE, long-duration/clock-margin/thermal qualification, production PCIe
  DMA/recovery and live DDR scrub/retirement. Much of this is integration and
  qualification work, rather than an unidentified PCB connection. See the
  cumulative [acceptance matrix](../LIMITATIONS.md).

PCIe2 is intentionally omitted, not a prerequisite to resolve. The selected
public FPGA device target builds and runs; exact custom marking/package
equivalence and untraced individual nets remain separate evidence limits.

## Confirmed power-part markings — 2026-10-22

User-reported EN2342QI at PU10/PU15/PU16, `3105XXHC1547` at PU8 and
`Y1602AV548224` at PU13 now have a [vendor-backed identification record](POWER_COMPONENTS.md).
PU8 is ER3105DI, correcting the community ER2105DI listing. These IDs do not
establish actual rail voltages, power coverage or FPGA control connections.
