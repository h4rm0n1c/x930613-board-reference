# Card identification

| Item | Established information | Evidence context |
| --- | --- | --- |
| Board | Microsoft X930613-001 / Storey Peak | Development target; community board identification |
| Related assembly | HP 861309-001 Rev B | COMMUNITY-CONFIRMED board collection |
| FPGA target | Stratix V GS, `5SGSMD5K1F40C1` | CONFIRMED Quartus build target and successful volatile loads |
| JTAG ID | `029070DD` | CONFIRMED cable scan |
| USB interface | FT232H, USB ID `0403:6014` | CONFIRMED USB/JTAG operation |
| Memory devices | SK hynix `H5TC4G83BFR-PBA` | CONFIRMED user inspection of installed and spare cards |
| Memory organization | Nine x8 devices, 72 physical bits, 64 data bits plus ECC | Recovered design and operating memory interface |
| Data capacity | 4 GiB before page exclusions | CONFIRMED full-address-space memory tests |
| Host connector | Physical x16, two separate x8 HIP groups | Full slot links Gen2 x8 through HIP X0 / AV38 group on this card; see [PCIe](05-pcie.md) |
| Network connectors | Two QSFP cages, four lanes each | CONFIRMED eight-lane DAC test |
| Configuration storage | 32 MiB readable through serial flash loader | CONFIRMED two identical complete readbacks |

CONFIRMED on saved card data: the FRU common-header and Product Info checksums pass.

| FRU field | Recorded value or meaning |
| --- | --- |
| Manufacturer | Microsoft |
| Product | SPFPGA |
| Part | X930613-001 |
| Product version | 2.0; not independent PCB revision evidence |
| Serial | Unit-specific value retained locally; encoded field includes a trailing space |
| Asset tag | Literal `0000000` |
| FRU file ID | Literal `0`, followed by a space |
| Custom fields | `A`, followed by a space; `N/A`; meanings UNKNOWN |
| Board Info area | Absent; no standard manufacturing date |

The valid FRU occupies 88 contiguous captured bytes.
Its header begins at raw-stream index 13,295.
Treating that position as absolute EEPROM address zero remains INFERRED.
Neither blank bytes nor absent FRU areas establish application storage ownership.

The public Quartus part name is a working target.
The exact equivalence to every custom package marking remains UNKNOWN.
Do not assume every inexpensive used card has the same memory faults.
Identify each card and generate its own bad-page map.

The FPGA target provides 172,600 ALMs, 2,014 RAM blocks, 1,590 DSP blocks, and 72 PLL resources.
The accepted combined fit uses 45,265 ALMs, 66,041 registers, and 323 RAM blocks.
It passes the documented bounded timing review.
The GoblinDMA platform image `0CzORQ` uses 19,566 ALMs, 326 RAM blocks and no DSP blocks.
That leaves about 153,000 ALMs for applications before routing limits.
Capacity use is not a measure of design readiness.

The visible Nios II JTAG node belongs to transceiver reconfiguration IP.
It is not the application processor.
The memory allocator, ECC service, control registers, and packet services use RTL.

Evidence: [October 26 evidence register](../evidence/2026-10-26/findings.json), [hardware inventory](../docs/HARDWARE.md), [platform architecture](../docs/APPLICATION_PLATFORM.md), and [pin register](../docs/PIN_MAP.md).
