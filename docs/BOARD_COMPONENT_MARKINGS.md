# Component markings confirmed by the user

2026-10-22. Evidence source: the user's direct visual inspection. These are
markings on the card. Electronic follow-up is recorded separately in
[direct-slot host reads](DIRECT_SLOT_SMBUS_DISCOVERY.md) and
[FPGA management qualification](DIRECT_SLOT_FPGA_MANAGEMENT.md). The later
[reusable service](BOARD_TELEMETRY_SERVICE.md) also reads both U5/U38 interfaces
through its actual on-card publisher and registers.

| Reference | Exact reported marking | Interpretation and evidence |
| --- | --- | --- |
|U2|`25Q256A 83E40`|**CONFIRMED marking.** Micron N25Q256A 256-Mbit/32-MiB family; Micron's marking note lists this code. The complete ordering suffix is not uniquely established by this abbreviation.|
|U5|`T411A`|**CONFIRMED marking/vendor match:** TI TMP411A SOIC family. TI lists T411A for TMP411AD/ADR; the A variant has fixed seven-bit address0x4c. Host and FPGA both read manufacturer55/device12 at0x4c; corrected FPGA reader reports31.5°C local and33.3125°C remote. Remote route/fault validity remains UNKNOWN.|
|U16|`4128BWP`|**CONFIRMED marking.** Consistent with the community/workbook M24128-BW 128-kbit/16-KiB EEPROM identification. Exact top-mark decoding to an ordering code is not independently established by the inspected ST source. Address0x51 yields a checksum-valid matching card FRU via host; our FPGA ACKs it on AW26/AV26. **INFERRED:** the FRU starts at offset0; with a16-KiB capacity, the pointer-free dump began at `0x0c11`. See [stream alignment analysis](DIRECT_SLOT_SMBUS_DISCOVERY.md).|
|U38|`A219`|**CONFIRMED marking/vendor match:** TI INA219A in DCN eight-pin package. This resolves the A-grade family; packaging/shipment suffix is not unique. Host reads INA219-compatible registers at0x41; our FPGA also ACKs0x41 on AW26/AV26. Shunt R416 is1mΩ (see visual evidence below); sensed-rail coverage remains UNKNOWN; calibration is0.|
|R416|`R001`|**CONFIRMED user visual inspection:** 1mΩ shunt, with traces from opposite ends going directly to U38. This establishes the shunt connection and nominal current scale; tolerance and total supply coverage are not established.|
|U9|PI6CEQ20200, confirmed as previously described|**CONFIRMED user base-part identification.** Full marking/suffix was not transcribed. [Recovered interface](PCIE_CLOCK_BUFFER_INTERFACE.md); host0x6a returns count5 and ID06, and our FPGA ACKs0x6a on AW26/AV26.|
|U65|`DG04AP0500`|**CONFIRMED user marking.** Manufacturer, line breaks, package, part identity and board function remain UNKNOWN. Preserve this exact transcription separately from the community `F DG06A` entry.|

Earlier user confirmations also cover U74 P617A/PCA9617ADP and Hynix DDR3L
PBA parts. Those do not need another existence check.

## Primary references

- [TI TMP411 datasheet and package addendum](https://www.ti.com/lit/gpn/TMP411):
  marking table and address table; a remote-diode input is a capability, not
  proof of which point on this board it senses.
- [TI INA219 datasheet and package addendum](https://www.ti.com/lit/ds/symlink/ina219.pdf):
  A219 mapping. Address selection is hardware-dependent; the community0x41
  address now has on-card register/ACK evidence; actual strap continuity remains unmeasured. Do not infer amperes from identity alone.
- [ST M24128-BW product page](https://www.st.com/en/memories/m24128-bw.html)
  and [family datasheet](https://www.st.com/resource/en/datasheet/m24128-bf.pdf):
  family specification, not an independently recovered 4128BWP marking table.
- [Micron TN-12-24 preserved by Alliance Memory](https://www.alliancememory.com/wp-content/uploads/AllianceCoC-including_tn1224_Micron-spi_Flash-marking_27July2020_v1.pdf):
  maps25Q256A/83E40 to 256-Mbit N25Q ordering variants. Retain the raw marking
  instead of inventing a unique full order number.

## What this closes

The main peripheral markings are recorded. U5 and U38 no longer rest solely
on the community BOM. U2's E40 marking replaces the community C40 transcription
for this card. Neither the separate community flash dump nor its filename
becomes our factory image: the preserved own-card backup hashes stay authoritative.

Management-bus access is now measured on AW26/AV26. Next qualify remote
sensing, bus ownership and reusable application publication.
U74 detailed nets and U38/U16 strap continuity remain separate questions.
FRU storage stays reserved; identification is not application-storage allocation.
No further user inspection is required to continue independent artifact work.

## Power parts supplied in the same inspection

The user reports EN2342QI for PU10/PU15/PU16, PU8 `3105XXHC1547` and
PU13 `Y1602AV548224`. The [power-parts record](POWER_COMPONENTS.md) establishes
ER3105DI and EY1602SI-ADJ vendor marking matches, correcting the community
PU8 ER2105DI transcription. Rail voltages, destinations and signal routes
remain UNKNOWN.

## Placement observation — 2026-10-22

The user reports U5 and U16 at the same position on opposite board faces
(correcting an initial U15 reference). Shared SCL/SDA is a supported hypothesis
when combined with the workbook's monitor/FRU assignment; continuity and
which side of U74, if either, are still UNKNOWN.

## U65 — new marking, 2026-10-22

The user reports `DG04AP0500`. Exact-string and split-prefix searches through
web search and SearXNG did not yield a qualifying manufacturer marking match.
The [community BOM](https://github.com/ruurdk/storey-peak/blob/93b77fbe34628c8b00d33e6b389619512732fa04/BOM.md)
lists `F DG06A` under unknown parts. That is a different transcription and
does not establish a Fairchild identity on our card. A short matching logic
code alone is insufficient to assign a part or I2C function. Package/pin count
and printed-line boundaries are the next distinguishing evidence. No probe,
enable change or extra bus address follows from this marking.

## U38 shunt — user visual confirmation, 2026-10-22

The user identifies R416 marked `R001` and sees traces from either side going
straight to U38. **CONFIRMED by user visual inspection:** U38 uses the nominal
1mΩ R416 shunt. With the measured400µV shunt drop, I=V/R=0.400A. At the
same captured12.196V bus reading, calculated power is4.8784W (about4.88W).
These are conversions of the earlier capture, not fresh measurements.
Each signed INA219 shunt-register count (10µV) corresponds to10mA.
No device calibration write is needed for software conversion of raw readings.
This does not establish shunt tolerance or whether all card supplies pass through it.

## October27 related-board leads

The [reset/power audit](RESET_AND_POWER_OWNERSHIP.md) extracts Pikes BOM row19:
U65 is described as a dual N-channel MOSFET, with inconsistent Infineon/AON7812
notes. This supplies a power-stage lead; it does not identify our DG04AP0500.
Storey BOM's PU17 marking70H is community evidence only. Official manufacturer
tables permit incompatible LDO and reset/watchdog interpretations. No external
watchdog identity, full fitted marking or pin route is established.
