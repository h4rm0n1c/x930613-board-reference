# Storey Peak field guide

## Boot configuration

**CONFIRMED retained observations:** all8 factory-context and136 custom-image saved MSEL samples
read10010, Active Serial/fast POR.
Factory selection history, runtime watchdog settings, feed ownership and retry
remain open. No new hardware access.

## Purpose

This guide adds measured results to the public Storey Peak design material. It
is for engineers who know the board from the public repository, but have not
used the test system that produced these results.

The public [Storey Peak repository](https://github.com/ruurdk/storey-peak)
contains the board BOM, block diagram, reference project, firmware and pin
research. This guide does not replace those files. It records practical facts
that the public files do not establish on a working card.

## Evidence

**CONFIRMED** means tested or visually checked on one Microsoft X930613-001
card. **COMMUNITY-CONFIRMED** means reported for a related board or in a public
source. **INFERRED** means the result depends on an assumption. **UNKNOWN**
means the test did not answer the question.

The tests used one X930613-001 card in an x79 host. A result on this card does
not prove that every card or host has the same condition.

FPGA means the programmable logic device. I2C and SMBus are two-wire control
buses. PCIe x1 uses one PCIe lane. FRU is board identity data. PRBS is a test
bit sequence used to check a data path.

## Card identity from FRU

**CONFIRMED on saved card data:** manufacturerMicrosoft, productSPFPGA,
partX930613-001, product version2.0, serial06137S125376370A. Asset tag0000000
and FRU file ID0 are stored literals. Two custom fields containA andN/A;
their meanings are unknown. Both common/product checksums pass.
The record has no Board Info area or standard manufacturing date.
[Complete fields, encoding and provenance](CARD_FRU_IDENTITY.md).

## PCIe and SMBus

**CONFIRMED on our card, 2026-10-25:** a ten-minute observation recorded
Gen1 x4 at both link ends in all 121 samples. Control reads succeeded;
driver health and error flags remained unchanged. The preceding recovery
reported x8, so narrowing occurred before this observation. The user reports
that bumping the card during QSFP module removal caused narrowing.
Disabled AER reporting and uncleared sticky flags limit error
exclusion. See the [measurement and limits](PCIE_IDLE_OBSERVATION.md).

**CONFIRMED:** the first PCIe hard IP trained at Gen2 x1 through edge lane 0.
The mining riser was a separate host adapter used during our test. It is not
part of the Storey Peak card or its reference design. The adapter passed PCIe
lane 0 and card power, but did not connect SMBus. The card's management devices
therefore did not appear on the host's SMBus while that adapter was in use.

After the card was installed in the motherboard's full x16 slot and the host
rebooted, the PCIe link trained at x1 and the card's devices appeared on system
SMBus. Both functions worked in the same setup. PCIe lanes carry PCIe traffic.
SMBus uses separate sideband contacts. An x1 adapter must connect those
contacts and provide suitable line bias for the host to access the card's
management devices.

This test proves x1 PCIe and SMBus access together in this host and slot. It
does not prove that every x1 riser carries SMBus. Check the riser wiring before
debugging the FPGA design.

## Management buses

Four FPGA I2C pairs responded in read-only tests. The table gives FPGA package
pins and seven-bit device addresses.

| FPGA pins | Device | Address | Result |
| --- | --- | --- | --- |
| N7 / P7 | Programmable clock | `0x6e` | **CONFIRMED:** 24 registers read and four identical presets found. **INFERRED:** the register values decode as a nominal 644.53125 MHz setting. Output routing is not fully mapped. |
| AB24 / AC24 | NIC cage module memory, QSF QSFP0 | `0x50` | **CONFIRMED:** address and current-byte reads work; NIC-only connection identifies this bus. |
| AA25 / AB25 | Switch cage module memory, QSF QSFP1 | `0x50` | **CONFIRMED:** ACK with both DAC ends installed; NACK with Switch empty. |
| AW26 SCL / AV26 SDA | Shared monitor, FRU and PCIe sideband bus | `0x41`, `0x4c`, `0x51`, `0x6a` | **CONFIRMED:** host SMBus reads identify or match the current monitor, temperature sensor, FRU EEPROM and PCIe clock buffer. FPGA read-only tests also reach all four addresses. |

Use the QSF SCL and SDA directions for the two QSFP buses. The public workbook
uses different bus names and pin directions.
**CONFIRMED on our card,2026-10-25:** NIC uses QSF QSFP0, AB24 SCL/AC24 SDA;
Switch uses QSF QSFP1, AA25 SCL/AB25 SDA. Only NIC ACKs with Switch empty.
See the [controlled cage-identification record](QSFP_CAGE_MAPPING.md).
This identifies management buses; individual serial-lane correlation remains separate.

The host and FPGA reach the same AW26/AV26 bus. Coordinate access so two
controllers do not use it at the same time. A host driver can read slow sensor
and identity data over SMBus. The FPGA can provide a read-only fallback.

## Management devices and board markings

| Reference | Marking or identity | Result |
| --- | --- | --- |
| U5 | `T411A`, TMP411A temperature sensor | **CONFIRMED:** responds at `0x4c`. Local readings were about 31–33 °C. The remote input also reports a temperature, but its board connection and fault status are not qualified. |
| U38 | `A219`, INA219A current and voltage monitor | **CONFIRMED:** compatible registers respond at `0x41`. R416 is marked `R001` and connects to U38. Its nominal resistance is 1 mΩ. A saved 400 µV sample gives 0.400 A. At 12.196 V, the calculated power is about 4.88 W on the monitored rail. |
| U16 | `4128BWP`, consistent with M24128 128-Kbit EEPROM | **CONFIRMED:** the host read a checksum-valid IPMI FRU for Microsoft SPFPGA X930613-001 version 2.0. FPGA reads also reach `0x51`. **INFERRED:** the FRU starts at EEPROM offset zero; the exact part order code is not established from the marking alone. |
| U9 | `PI6CEQ20200`, PCIe clock buffer | **CONFIRMED:** host block read at `0x6a` returned device ID `0x06`. FPGA read-only access also works. The complete output routing is not mapped. |
| U74 | `P617A`, PCA9617A I2C buffer/repeater | **CONFIRMED:** the marking identifies the part family. Its enable and board net connections are not mapped. |
| U65 | `DG04AP0500` | **UNKNOWN:** manufacturer and function are not identified. |
| R416 | `R001`, 1 mΩ shunt | **CONFIRMED by visual inspection:** both ends connect to U38. The monitored rail is not known to cover total card power. |
| PU10, PU15, PU16 | `EN2342QI` buck converters | **CONFIRMED by marking:** part identity. Output rails and control connections are not mapped. |
| PU8 | `3105XXHC1547`, ER3105DI buck converter | **CONFIRMED by marking:** the part is ER3105DI. This corrects the public BOM's ER2105DI entry. |
| PU13 | `Y1602AV548224`, EY1602SI-ADJ linear regulator | **CONFIRMED by marking:** the part identity. Output rail and control connections are not mapped. |

The EEPROM contains board identity data. Do not treat it as application settings
storage. A pointer-free, read-only EEPROM stream produced the valid FRU. Linux
also labelled the device as SPD through its `at24` driver. That software label
did not identify the EEPROM type.

The current and power values above are conversions of saved samples. They do
not show total card power. U5's remote temperature is not yet a qualified board
temperature.

The card's LED0 is on FPGA package pin A11. **CONFIRMED:** the test endpoint
changed LED0 through PCIe BAR0 writes. This is a useful basic check for the
tested endpoint. It does not define a production register interface.

## DDR3 and ECC

**CONFIRMED:** the card has nine Hynix `H5TC4G83BFR-PBA` devices. The design uses
a 72-bit interface: 64 data bits and 8 ECC bits. The memory controller
initializes and calibrates on this card.

The startup test checks memory and excludes failed 4 KiB pages from allocation.
The card has 1,048,576 pages in its 4 GiB address space. Recorded starts found
a small number of bad pages; the count changed between starts. Bounded host to
FPGA to host payload tests passed through allocated healthy pages.

This establishes startup screening and basic data transfer. It does not
establish that a bad physical cell always maps to the same page, or prove
application recovery from a new uncorrectable error during use. Runtime page
retirement and application data replacement still need qualification.

## QSFP data paths

**CONFIRMED with a QSFP DAC between the two cages:** all eight logical
transmit/receive paths operated at once. The measured mapping is:

```text
TX n -> RX (n XOR 4)
```

All eight paths passed PRBS tests in both directions at 10.3125 Gbit/s per
lane. One 30-second test covered 2.475 trillion PRBS bits with no bit errors or
loss of lock.

This proves the raw FPGA transceiver paths with that DAC. It does not prove
Ethernet packets, bonded 40 GbE, physical cage A/B labels, or module reset,
presence and low-power controls.

## DAC identity and remote sensor status

**CONFIRMED on our card,2026-10-25:** the NIC end identifies as Ubiquiti Inc.
DAC-QSFP28-0.5M, revisionA3, serial<redacted-serial>. Both identity checksums pass.
The part number declares0.5m; the whole-metre length code1 includes sub-metre cables.
These are EEPROM declarations, not new line-rate acceptance.

TMP411 returns status80 in three samples: ADC BUSY set, OPEN and temperature
alarm flags clear. Local temperature is29.5°C and remote32.625–32.75°C.
Remote location and absolute accuracy remain unqualified. The saved decoder
suppresses usable remote diagnostic temperature when OPEN is set.
See [capture, side effects and recovery](PERIPHERAL_IDENTITY_CHECKS.md).

## TMP411A alarm settings

**CONFIRMED on our card,2026-10-25:** local and remote high limits are85°C;
low limits are0°C. Both THERM limits are85°C with10°C hysteresis. ALERT is
unmasked in interrupt mode, with a one-measurement filter. N-factor correction
is0. TheA variant has no documented11/12 additive-offset registers.
[Two-pass capture and interpretation](TMP411_LIMITS.md).
These settings do not establish safe board temperatures or a working shutdown path.

## Configuration flash

**CONFIRMED:** U2 is marked `25Q256A 83E40`, a 256-Mbit (32 MiB) QSPI NOR
family. Two complete readbacks of this card matched. Both configuration image
streams passed their block CRC checks.

The image backups are not a settings map. Boot image selection and a safe
application settings area remain **UNKNOWN**. The flash and FRU EEPROM should
stay read-only until their ownership and recovery rules are understood.

## Not established

- The second PCIe hard IP and x8/x8 bifurcation were not qualified.
- The U38 rail does not have a known total-card power coverage. The regulator
  outputs, enable signals and power-good signals are not mapped.
- U74's board connections, JP1's function and U65's identity are unknown.
- The clock output routes and QSFP module control signals are unknown.
- The card does not yet have a qualified Linux driver for queued DMA, interrupts
  and PCIe error recovery.
- DDR runtime page retirement and application data recovery are not qualified.
- Factory boot selection and safe application settings storage are unknown.

## Use these results

- Keep PCIe and SMBus wiring separate in the design and host setup. A working
  x1 link does not prove that an adapter carries SMBus.
- Use AW26/AV26 for the shared monitor/FRU/PCIe sideband segment. Coordinate
  the host and FPGA before either accesses it.
- Use the measured QSF directions for the QSFP module buses.
- Keep the 4 KiB startup bad-page map. Do not allocate a page the scan marks
  bad. Add runtime retirement and application recovery before relying on DDR
  for long-running work.
- Treat the DAC result as raw lane validation. Add module control and packet
  tests for an Ethernet application.
- Preserve the factory flash and EEPROM images. The tests in this guide did
  not require persistent writes.

## Public source material

- [Microsoft Storey Peak repository](https://github.com/ruurdk/storey-peak)
- [Related Pikes Peak repository](https://github.com/wirebond/catapult_v2_pikes_peak)

Pikes Peak is a related board, not the same card layout. Use it as source
evidence. Confirm its pin names, addresses and electrical details on Storey
Peak before applying them.
