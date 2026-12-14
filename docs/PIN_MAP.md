# Storey Peak FPGA net and pin map

This is a practical map assembled from the archived Storey Peak reference QSF
and the community FPGA-I/O workbook. It is a source cross-check, not a
manufacturer schematic or electrical measurement. The legacy reference project
assigns 217 FPGA package pins; the workbook has useful descriptions for clocks,
management I2C and LEDs, while PCIe/DDR assignments are principally in the
QSF and DDR recovery material. Our Quartus builds also fit PCIe1 onto the same
device/pin group, and the user-confirmed lane-0 riser test validates that this
HIP can communicate over that path.

**Cage presence (2026-11-12):** neither Switch-cage nor NIC-cage ModPrsL reaches an FPGA user pin
(CONFIRMED by boundary scans of our card). QSFP ResetL/LPMode/ModSelL/IntL and TMP411 ALERT/THERM routes remain UNKNOWN.
## Clocks, management I2C and LEDs

The vendor's
exact F1517 package table gives the optional/configuration functions of seven measured-low pads: AR34/RZQ_0,AK6/RZQ_1,J6/RZQ_4,AN34/CLKUSR,
AP34/DEV_OE,AM34/DEV_CLRn,AN30/PR_REQUEST. These are **CONFIRMED vendor
capabilities**, not measured board net identities. Vendor unused-ground
guidance fits their observed levels; actual ground/resistor connections remain
**INFERRED/UNKNOWN**. Keep these pads input-only in discovery designs.

| Function | Reference net | FPGA pin(s) | Cross-check / caveat |
| --- | --- | --- | --- |
| Board oscillator, 125 MHz | `CLK_125M` | M23 | Workbook calls this OSC2, 125 MHz. Used by current LED test and as the PCIe transceiver reconfiguration clock. |
| PCIe1 reference clock | `CLK_PCIE1` | AF6 / AF5 negative | First x8 HIP group; QSF active assignment. |
| PCIe2 reference clock | `CLK_PCIE2` | AF34 / AF35 negative | Second x8 HIP group; QSF active assignment. |
| QSFP/transceiver clock input | `CLK_QSFP_OSC` | T7 / T6 negative | QSF names it; workbook describes a programmable clock source. Exact generator output/frequency relationship remains to be measured. |
| Monitor/FRU/PCIe-sideband I2C | `I2C_MON_SCL/SDA` | AW26 / AV26 | QSF pair. Workbook calls this `i2c0` and associates it with U5/U16; LiteX calls the physical pair bus3. Direct-slot host and FPGA transactions now reach U5, U16, U38 and U9; see [measured map](DIRECT_SLOT_FPGA_MANAGEMENT.md). Earlier low samples were in the mining-riser setup. Link width and sideband continuity are separate: x1 operation needs the SMBus contacts/path present and the lines correctly biased. |
| Clock-generator I2C | `I2C_IDT_SCL/SDA` | N7 / P7 | QSF pair; the independent LiteX board port names it bus 0. Our passive pad sample measured both lines high in 64/64 reads. The workbook instead calls it `i2c1`. Community BOM identifies U4/OSC3 as IDT8N4Q001 at 7-bit address `0x6e`; **CONFIRMED:** after correcting repeated-START setup timing, pointer-zero reads at nominal100/10/1kHz return `0x33` on our card. [Measured record](CLOCK_MANAGEMENT_READ.md). A subsequent [24-register snapshot](CLOCK_REGISTER_SNAPSHOT.md) succeeds and decodes four identical presets consistent with nominal644.53125MHz. Earlier read-address NACKs remain historical evidence; exact device identity is not established by these bytes. |
| QSFP0 I2C (QSF naming) | `I2C_QSFP0_SCL/SDA` | AB24 / AC24 | **CONFIRMED on our card2026-10-25: NIC cage.** With only NIC connected, address0x50 ACKs. Directions were qualified previously. [Cage evidence](QSFP_CAGE_MAPPING.md). Workbook A/B labels remain a separate namespace. |
| QSFP1 I2C (QSF naming) | `I2C_QSFP1_SCL/SDA` | AA25 / AB25 | **CONFIRMED on our card2026-10-25: Switch cage.** With Switch empty, address0x50 NACKs; it ACKed with both DAC ends installed. [Cage evidence](QSFP_CAGE_MAPPING.md). Workbook A/B labels remain a separate namespace. |
| Eight board LEDs | `LEDS[7:0]` | A8, B8, C8, C9, C10, B10, A10, A11 | Reference QSF order is LEDS[7] at A8 down to LEDS[0] at A11. Workbook uses indices [8:1], an apparent naming offset. Current design drives LED0 at A11; the user confirmed visible response. |

### I2C bus numbering and measured monitor-bus access

The QSF and LiteX platform agree on physical pins for the IDT and two QSFP buses,
but their bus numbering differs from the workbook: LiteX calls the IDT pair on
N7/P7 bus0, QSFP pairs on AB24/AC24 and AA25/AB25 buses1 and2, and the monitor
pair on AW26/AV26 bus3. The LiteX report at revision
`c2abe2465dbe72de385a4c8b453ffb31c2d86bbb` is a community result from another
test card. On our card, the user confirmed the mining riser connected PCIe lane
0 and power but omitted SMBus. In that setup AW26/AV26 read low and management
devices were not host-visible. After installing the card in the full motherboard
slot and rebooting, x1 PCIe and system SMBus access worked together; input-only
samples measured the pair high and bounded FPGA transactions reached
0x41/0x4c/0x51/0x6a. For x1 use, preserve the SMBus sideband contacts and provide
appropriate pull-ups; PCIe lane width alone does not establish sideband access.

## QSFP I2C naming discrepancy

**Resolved for our card on2026-10-21:** the QSF SCL/SDA directions pass a
bounded current-address read on both pairs; both swapped directions NACK.
[Physical evidence](QSFP_MANAGEMENT_READ.md). The workbook labels below remain
source history, not authority to reverse the measured directions. Physical cage
left/right and module sideband routing are still unknown.

The FPGA-I/O workbook labels QSFP A's `i2c2_scl/sda` as AB25/AA25 and QSFP B's
`i2c3_scl/sda` as AC24/AB24. The reference QSF instead labels QSFP1 SCL/SDA
as AA25/AB25 and QSFP0 as AB24/AC24. Thus the same two pin pairs appear in the
same module groups but SCL and SDA are exchanged relative to the workbook; the
QSF's 0/1 cage names are also not established as A/B. QSF history shows these
assignments date to the original 2020 “Add I2C for QSFPs” commit; no later
correction is present in the preserved reference history. The subsequent
measured current-address reads settle SCL/SDA in favor of that QSF on our card.
Use those directions for reviewed management reads; they do not establish
physical cage labels or authorize module sideband/control writes.

## PCIe serial lane groups


**Current own-card evidence:** the selected PCIe1 x8-capable HIP negotiates
Gen2 x1 through the user-confirmed edge-lane-0 riser, with exact-image control
and DDR-payload trials. This establishes the deployment's first-lane path;
it does not independently trace every connector/HIP channel or qualify all
widths. PCIe2 remains intentionally absent. Earlier Gen1/lane-detection results
below are historical; see [STATUS](../VALIDATION.md) for current evidence.

Each lane below is a differential receiver and transmitter pair from the
legacy Storey Peak QSF. QSF signal index and physical connector lane numbering
are not assumed identical: the Stratix V HIP may reverse the internal lane
order, and our probe's RX masks have disagreed with the host/LTSSM link report.

**2026-11-10 change (CONFIRMED on our card):** our full-slot link is
the second block below (Hard IP X0, bank B0L). On it, with the six
transceiver settings in manual chapter 05, our probe image holds Gen2 x8; every earlier image used
the first block (X202) and was marginal. Platform builds now retarget the
`pcie1_*` ports to this group by default (`scripts/pcie-hip-x0.py`,
`CATAPULT_PCIE_HIP=x0`; `x202` reproduces old images). Names in the table are
historical: "PCIe1" is X202/B0R, "PCIe2" is X0/B0L.

| HIP group | PERST# | Refclk (+/−) | RX+ pins, indices 0–7 | RX− pins, indices 0–7 | TX+ pins, indices 0–7 | TX− pins, indices 0–7 | Evidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| PCIe1 / first block | AB28 | AF6 / AF5 | AV2, AT2, AP2, AM2, AH2, AF2, AD2, AB2 | AV1, AT1, AP1, AM1, AH1, AF1, AD1, AB1 | AU4, AR4, AN4, AL4, AG4, AE4, AC4, AA4 | AU3, AR3, AN3, AL3, AG3, AE3, AC3, AA3 | Active in QSF and current x8 PIO build. User's lane-0 riser confirms a Gen1 x1 link using this HIP group. Exact HIP channel/edge-lane correspondence remains unresolved. |
| PCIe2 / second block | AC28 | AF34 / AF35 | AV38, AT38, AP38, AM38, AH38, AF38, AD38, AB38 | AV39, AT39, AP39, AM39, AH39, AF39, AD39, AB39 | AU36, AR36, AN36, AL36, AG36, AE36, AC36, AA36 | AU37, AR37, AN37, AL37, AG37, AE37, AC37, AA37 | Active in QSF and dual-HIP probe. Current functional lane-0 image does not instantiate it. |

Community mapping and prior x8-capable probe observations suggest PCIe1 is
edge lanes 0–7 and PCIe2 is edge lanes 8–15. Treat this as **supported but
not schematic-confirmed**. The current lane-0 x1 link establishes a working
route, not the full eight-lane index permutation. See [STATUS](../VALIDATION.md) for
the contradictory zero RX-mask observation and earlier x2 snapshot.

## QSFP data-lane assignments and candidates

**Current own-card evidence (2026-10-18):** both groups below carry raw
10.3125-Gbit/s data through the attached same-card DAC, with logical pairing
TXn -> RX(n XOR 4). All eight simultaneous lanes passed the bounded 30-second
integrity test. These serial assignments are now **CONFIRMED for that test**;
physical left/right cage labels, module controls and packet-mode PCS/MAC
operation remain unverified. See [STATUS](../VALIDATION.md) for exact-image evidence.

The historical source evidence below predates that measurement. The latest
preserved reference top-level comments out the QSFP serial ports,
but history contains one revision where QSFP0's data assignments and RTL were
active. These assignments therefore have stronger source support for QSFP0
than for QSFP1. The later raw-lane measurements establish live function for
both groups, but logical names have not been matched to left/right cages.

| Port in QSF | RX+ pins [0–3] | RX− pins [0–3] | TX+ pins [0–3] | TX− pins [0–3] | State |
| --- | --- | --- | --- | --- | --- |
| QSFP0 | V2, T2, P2, M2 | V1, T1, P1, M1 | U4, R4, N4, L4 | U3, R3, N3, L3 | **CONFIRMED raw-lane function on our card.** Earlier active community assignment in `eb6a54f1`; physical cage identity and packet operation unverified. |
| QSFP1 | K2, H2, F2, D2 | K1, H1, F1, D1 | J4, G4, E4, C4 | J3, G3, E3, C3 | **CONFIRMED raw-lane function on our card.** Earlier commented community candidate; physical cage identity and packet operation unverified. |

### Historical SerDes reconstruction and two-cage test rationale

The following source-based rationale is preserved as history. Later raw-PMA
fitting and DAC measurements establish dual-group operation for the exact
reviewed image; they do not qualify the new hard BASE-R clock plan or prove
independent absolute reference-clock accuracy.

GitHub issue [#1](https://github.com/j-marjanovic/pp-sp-reference-design/issues/1)
cross-references the Occamlab QSFP connector table with the Stratix V `5sgsd5`
pin dump. It maps logical QSFP0 to transceiver channels R10–R13 and QSFP1 to
R14–R17. The issue author explicitly says the proposed QSFP1 assignments were
not validated on hardware. The package-pin data in the dump is consistent with
the QSF assignments above. This is strong **COMMUNITY-CONFIRMED source
evidence**, not an independent board trace, a measurement on our card, or proof
of signal integrity.

Both four-lane groups sit on the right side of the FPGA: R10–R11 are in
`GXB_R1`, and R12–R17 are in `GXB_R2`. The board's only named QSFP reference
clock, `CLK_QSFP_OSC` on T7/T6, is the device pin `REFCLK5R` in `GXB_R2`. Intel's
Stratix V transceiver handbook says a dedicated refclock can reach any
transmitter PLL on the same device side through the reference-clock network.
Therefore one clock source serving both cage groups appears architecturally
possible, but the exact channel/PLL assignment and Quartus 25.1 fit still need
verification. This is a source-based inference, not a board measurement.

This mapping makes a DAC between the card's two cages a plausible test setup:
the FPGA can be configured as both ends, with cage0 TX lanes connected through
the cable to cage1 RX lanes and vice versa. The recovered working MAC design is
only one-cage wide, however. A same-card test needs both four-lane transceiver
groups configured; a basic PRBS/counter test is a more direct first milestone
than assuming a complete two-port Ethernet link. Physical cage orientation,
module controls, and cable compatibility remain unresolved.

The `eb6a54f1` “Add 40G Ethernet MAC” revision connects a four-lane MAC to
QSFP0 and maps its reference clock to `CLK_R_REFCLK5` (T7/T6); its SDC gives
that input a 1.551 ns period. This is the archived design's timing assumption,
not a measurement of the clock on our card. The later `4b3b1399` commit reduces
the transceiver reconfiguration interface count from 16 to 8 and removes the
second cage's reconfiguration wiring, explicitly targeting one QSFP+. The
MAC's client TX data and valid inputs are tied to zero, so that RTL does not
send deliberate Ethernet frames. However, a separate contemporaneous
[report from the same Storey Peak board series](https://j-marjanovic.io/stratix-v-accelerator-card-from-ebay-part-4.html)
documents 40-Gb/s full-duplex link to an Intel X710, all four lane eye scans,
and a host-originated ARP packet captured at the FPGA MAC. It identifies the
cable as Mellanox 670759-B23 and says it used the on-board 644.53125-MHz
oscillator. This is **COMMUNITY-CONFIRMED on the author's card**, not a result
on our exact card or a quantified BER result.

The historical Nios program reads a module EEPROM at 7-bit address `0x50` and
reports clock/PLL/CDR/PCS status. Its function called `qsfp0` opens
`I2C_QSFP_1_NAME`, while the latest software instead opens `I2C_QSFP_0_NAME`
for `qsfp0`. This naming discrepancy, plus the workbook/QSF SCL/SDA
disagreement above, means do not select an I2C bus by software label alone.
The reference QSF does not assign identifiable module-present, module-select,
reset, low-power or interrupt nets; their board routing remains **UNKNOWN**.
Before touching these controls, resolve them from the exact connector pin map
or unpowered-board tracing. See [CARD_DOSSIER](CARD_DOSSIER.md#historical-40gbe-integration)
and CORPUS (not published: private source-corpus inventory (local paths); sources are cited in evidence/external-acquisitions.tsv) for source
revisions and vendor test-path references.

## DDR3 interface

**2026-10-26 source audit:** the older MorriganR DDR README leaves A6 blank
and duplicates B29 for DQ21/DQ69 and A28 for DQ23/DQ71. The later reference
assigns A6 to N25 and uses different byte/bit ordering. Do not copy the older
snippet over our measured working constraints. See the
[comparison and source identities](COMMUNITY_SOURCE_AUDIT.md).


The reference QSF has a 72-bit EMIF data bus. Its memory interface has 127
`memory_mem_*` package-pin assignments plus the `oct_rzqin` input at B34. The
validated, generated CSV is `build/reference-ddr-pinmap.csv`, produced by
`make reference-ddr-pinmap`; the source assignments remain community evidence,
not a verified schematic or measurement. The board BOM and DDR3 pin-recovery
project describe nine 4-Gbit x8 devices: eight data devices plus one check-byte
device. The reference Qsys identifies the EMIF as version 19.1, 72-bit, 800
MHz, ECC enabled and 1.35-V DDR3L, but `MEM_DEVICE` is `MISSING_MODEL`. Quartus
25.1 recognizes the EMIF component while full legacy Qsys generation fails on
Nios II and PCIe components. See
[CONFIGURATION_AND_DDR](CONFIGURATION_AND_DDR.md) for the complete inventory.
The exact DQ-to-DQS/DM signal mapping and usable capacity remain unverified.
The installed chips are user-confirmed as H5TC4G83BFR-PBA. DDR calibration
and a four-word volatile scratch BIST passed on our card, confirming correct
readback for 256 bytes with no ECC error reported. A 64-KiB walking-one/zero
test also passed on-card, covering every data-bit position with no reported
ECC error. A sparse one-hot address test also passed through address bit 25
(the 2-GiB byte offset). Contiguous capacity and ECC correction remain
unverified. Quartus still uses a generic device model because it has no named
preset for this part.

## Thermal assumptions in the reference project

The reference QSF sets Quartus' cooling preset to **“23 MM HEAT SINK WITH 200
LFPM AIRFLOW”**, a board thermal model of “NONE (CONSERVATIVE)”, and a core
junction range of 0–85 °C. These are design/estimation inputs, not measured
fan curves or proof that our heatsink contact is good. They do explain why the
reference design assumes forced airflow; do not use the card for sustained
DDR/QSFP stress without the required airflow and temperature monitoring.

## FT232H, JTAG and unused-pin bias

**Decision (2026-10-13): retain Quartus 25.1's current default reserved-pin
state, tri-state with weak pull-ups, and add no global QSF override.** This
avoids changing the electrical state of otherwise unused user I/Os without a
board-specific reason. It is not a proposed way to preserve JTAG: JTAG is a
dedicated configuration interface, and the sources below indicate the global
unused-user-I/O policy should not affect it. Keep USB/JTAG/UART pins out of the
inventory design.

**COMMUNITY-CONFIRMED for the Storey Peak family:** the preserved
`ruurdk/storey-peak` BOM identifies X930613-001 / HP 861309-001 Rev B, U3 as
an FT232H, J3 as internal USB and J5 as JTAG. Its FT232H Quartus driver says
it supports the on-board FT232H as a JTAG interface on Pikes Peak and Storey
Peak. The exact FPGA D-pin-to-JTAG net routing is not shown in a board
schematic, but our card's `JTAG-MPSSE-Blaster` enumeration and successful
volatile JTAG configuration are **CONFIRMED** in [VALIDATION](../VALIDATION.md).
The board documentation describes FT232H MPSSE/JTAG use; it does not establish
a separate FTDI UART connection to FPGA user I/O.

Intel's Stratix V handbook lists TDI, TMS, TCK, TDO and TRST as JTAG
configuration pins, with no user-mode I/O function. The Quartus Standard user
guide describes the global unused-pin option as applying to unused pins/I/O
and recommends checking the generated `.pin` report against the PCB. From
these sources, the weak-pull-up reservation for unused *user I/O* is not
expected to alter the dedicated JTAG path. This is an inference from the
device pin classes and FT232H use, not a traced schematic net.

The Quartus 25.1 fit for the inventory image reports unassigned package I/Os
as `RESERVED_INPUT_WITH_WEAK_PULLUP`; this is the current compiled default and
the selected policy.
The preserved board reference QSF sets instance-level weak pull-ups only on
`I2C_MON_SCL/SDA` (AW26/AV26). The workbook notes weak pull-ups for the
corresponding monitor/FRU I2C pair in standalone mode. Neither source supports
changing the global unused-pin policy to affect JTAG. Do not drive unused pins,
and leave the USB/FT232H and dedicated JTAG path out of the design. A
UART-mode route from the FT232H to fabric I/O remains
**UNKNOWN** because no board schematic or explicit UART pin map was found.

## Sources and confidence

- Archived reference QSF/top-level/Qsys: `pp-sp-reference-design` at commit
  `15e382ec0663fa666e09633eec353ffcc7b49dcf`.
- Community FPGA-I/O workbook: `catapult-v2-StoreyPeak-RE` at commit
  `0efd9c53f54791a837aa0937812b7de499ca676b`.
- Independent DDR pin-recovery source: `Microsoft-Catapult-DDR3L-pinout` at
  commit `a7048550b60390934738f3046b84fbb842a55f20`.
- Storey Peak board/FT232H source: `ruurdk/storey-peak` at commit
  `93b77fbe34628c8b00d33e6b389619512732fa04`; see the tracked local copies and
  hashes in CORPUS (not published: private source-corpus inventory (local paths); sources are cited in evidence/external-acquisitions.tsv). Its pin workbook is a community RE source, not
  a schematic.
- Vendor pin guidance: [Stratix V Device Handbook, configuration pins](https://docs.altera.com/r/docs/683665/current/stratix-v-device-handbook-volume-1-device-interfaces-and-integration/device-configuration-pins)
  and [Quartus Prime Standard Edition PCB Design Tools User Guide](https://www.intel.com/programmable/technical-pdfs/qps-ugs.pdf).
- Our exact-card confirmation: PCIe1 x1 lane-0 enumeration, BAR0 PIO read/write
  and visible LED response, recorded in [VALIDATION](../VALIDATION.md). Community I2C claims are indexed in CORPUS (not published: private source-corpus inventory (local paths); sources are cited in evidence/external-acquisitions.tsv); they are not measurements on this card.
