# X930613-001 card map and reverse-engineering inventory

This is the subsystem-level inventory for the single Storey Peak card in the
development machine. It distinguishes measurements on our card from details
found in community sources. The public BOM and reference projects are valuable
but are not a manufacturer schematic; part markings, board revisions and
signal routing still need confirmation on the physical unit. For current
card-specific answers that public documentation does not provide, see the
[solved-mysteries ledger](SOLVED_MYSTERIES.md) and [current status](../VALIDATION.md).
This dossier retains an early investigation baseline; dated unknowns below are
superseded where newer measured evidence is linked from those pages. See also
[test history](../VALIDATION.md) and the
[single-card next-step plan](../LIMITATIONS.md), plus the detailed
[net and pin map](PIN_MAP.md).

## Board identity and system context

The [complete saved FRU record](CARD_FRU_IDENTITY.md) identifies Microsoft
SPFPGA,X930613-001,product version2.0,serial06137S125376370A. This is direct
own-card EEPROM evidence. Physical PCB revision and custom-field meanings
remain separate; the record contains no standard manufacturing date.

The board is identified by the user as Microsoft X930613-001. The community
Storey Peak BOM associates that with HP 861309-001 Rev B. Our running test
configuration identifies the FPGA JTAG ID as `029070DD`, and Quartus 25.1
builds for `5SGSMD5K1F40C1`. The older community BOM gives a Microsoft-specific
Stratix V GS part marking that does not follow the standard ordering code;
the silicon identity should therefore be recorded from the actual package and
Quartus/JTAG reports rather than inferred from a reseller description.

Storey Peak is the Catapult v2 PCIe-card variant of the related Pikes Peak
mezzanine design. Public descriptions show two PCIe Gen3 x8 hard-IP links on
one x16 edge connector, two QSFP+ cages, and 4 GB ECC DDR3 (4.5 GB including
the check-byte devices). The reference project has two HIP instances, a 72-bit
DDR3 EMIF, Nios II software, four I2C controllers, clock measurement, LEDs and
memory-test logic. The latest preserved top-level has QSFP serial pin
declarations commented out, but history contains a substantial earlier
single-cage 40GbE MAC integration; see the historical integration note below.

## Subsystem inventory

This table retains the early investigation baseline; use [STATUS](../VALIDATION.md)
and the [solved-mysteries ledger](SOLVED_MYSTERIES.md) for current acceptance.
**2026-10-21 management update:** both QSFP I2C pairs
now have [measured read evidence](QSFP_MANAGEMENT_READ.md), and the clock's
[complete24-register snapshot](CLOCK_REGISTER_SNAPSHOT.md) succeeds. Four
identical clock presets imply nominal644.53125MHz. Earlier clock read-address
NACKs below are superseded by the timing correction and successful reads. The
direct-slot result also resolves access to the monitor/FRU segment; detailed
U74 wiring and some sensor qualifications remain open.

| Subsystem | What current evidence says | State on our exact card | Useful reverse-engineering path |
| --- | --- | --- | --- |
| FPGA and configuration | Stratix V GS, custom board part marking; JTAG through FT232H. Community BOM lists 32 MiB Micron SPI NOR. | **Measured:** JTAG ID `029070DD`; Quartus 25.1 device target works; volatile SOF load works. **Unknown:** exact die/package marking, boot scheme and our factory-flash contents. Community source suffixes conflict (Micron BOM vs. `.bin` label), and one JIC template names EPCQ256. | The read-only source comparison and artifact hashes are in [CONFIGURATION_AND_DDR](CONFIGURATION_AND_DDR.md). Reconcile the source format first; identify/dump the live flash only after a reviewed read-only procedure and recovery path are documented. Do not write it during RE. |
| PCIe connectors and HIPs | Two Gen3 x8 HIPs are assigned to the x16 edge connector, intended for bifurcated x8/x8 use. Board-level PCIe buffer is listed as Pericom PI6CEQ200. | **Measured:** PCIe1 x8 HIP boot-enumerates at Gen1 x1 through edge lane 0 with the riser; BAR0 MMIO works. A prior full-slot test linked x2. Adaptec coexists on a separate root port. **Unknown:** exact edge-lane-to-transceiver mapping, why status masks read zero, x8/Gen2/Gen3 operation, buffer programming/state, and PCIe2 in the current design. | Reconcile generated HIP pin assignments, upstream QSF history, lane reversal and Intel HIP lane mapping. Add trusted status probes (LTSSM, lane-active, receiver detect/CDR, refclock, PERST). Read the PI6CEQ200 identity/configuration before considering changes. Test second HIP independently. |
| PCIe endpoint/register interface | Recovered reference Qsys has two Avalon-MM HIPs, BAR-backed status/PIO, and an address-span extender; it contains no `altera_avalon_dma` component. The current lane-0 test Qsys adds Quartus 25.1's stock Avalon DMA block as an experiment. | **Measured:** current custom function identifies as `1172:0001`, class `0xff0000`; BAR0 PIO writes/readbacks work. VFIO/IOMMU copies of 64, 72, 128 and 1,016 bytes passed with full payload and guard checks. Segmented copies of 2, 4, 8, 64 and 476 KiB passed, including page crossings and mapped guard-page checks; the 476-KiB copy used 119 source/destination pages and a guard page near the top of the low-1-MiB aperture. The stock DMA uses an 8-bit burst-count register while the HIP Txs interface is 7 bits; 1,016 bytes (127 beats) is the largest single request representable by both. Earlier 1-KiB and 4-KiB single-request tests were invalid due to count overflow, and an earlier 128-byte timeout occurred while the endpoint was degraded. The initial 1-MiB IOVA faulted at zero because the HIP fixed translator passes only low 20 bits. These observations characterize our test image, not a factory or recovered production DMA implementation. | Four maximum-size passes now succeed; extend repeated runs and measure throughput to characterize sustained reliability and performance. Address windows above 1 MiB require a reviewed HIP translator change. Separately inspect the recovered PIO/status and address-span-extender mappings, and design the production DMA interface from the desired host ABI. |
| DDR3L | Public BOM/reference describe nine 4-Gbit x8 devices, a 72-bit interface: 64 data bits plus ECC/check bits. Reference Qsys includes Stratix V DDR3 EMIF; custom `MemChecker` and Nios `mem_test` software exist. | **Unknown on our card:** calibration, capacity, timing margin, ECC behavior, sustained bandwidth, and whether all nine devices match the archived BOM. No DDR3 test has run. The 19.1 EMIF settings include `MEM_DEVICE=MISSING_MODEL`; Quartus 25.1 recognizes/parameterizes the IP in Qsys but the complete legacy system fails on missing Nios II/PCIe IP. | See [CONFIGURATION_AND_DDR](CONFIGURATION_AND_DDR.md) for the 128-pin QSF extraction, EMIF settings and migration blockers. Identify the exact DRAM model and resolve 25.1 EMIF generation before making a calibration image. Establish airflow, then expose calibration/ECC status and begin with bounded data/address tests. |
| QSFP+ cages and transceivers | Two QSFP+ cages are listed as 40-Gb/s interfaces, each with a separate module-management I2C bus and module EEPROM address `0x50`. Recovered pin evidence maps logical QSFP0 to Stratix V channels R10–R13 and QSFP1 to R14–R17; the latter mapping was proposed but not hardware-validated. A 2020 Storey Peak-family report documents a 40-Gb/s link to an Intel X710, four-lane eye scans and an ARP packet captured at the FPGA, using a Mellanox 670759-B23 DAC. | **COMMUNITY-CONFIRMED on another Storey Peak card:** one cage reached 40 Gb/s; host-to-FPGA receive traffic and four-lane eye scans were reported. **Source-based inference:** both cages may be testable as FPGA-to-FPGA link ends using a DAC and two configured transceiver groups. **Unknown on our exact card:** physical cage identity, module controls, lane mapping/polarity on the PCB, refclock/PLL fit, link, BER and cable compatibility. | Use the two-cage mapping as a test hypothesis. Inspect the cable, map the module-management bus and controls, then perform a bounded EEPROM/status read. Build a dual-group PRBS/status image and verify clock/PLL/CDR before attempting a two-port Ethernet design. |
| Clocking | Community BOM lists a fixed 125-MHz oscillator and an IDT/Renesas IDT8N4Q001 programmable clock source, with a 12-MHz reference also listed. The reference top measures board, QSFP and both PCIe reference clocks. | **Measured:** PCIe reference clock was counted near 100 MHz in the status-probe image; 125-MHz board clock is used by the LED design and transceiver reconfiguration. **Unknown:** exact clock-tree outputs, default configuration on our board, jitter and all endpoint/QSFP clock relationships. | Recover pin map and IDT register programming from upstream Nios C code; add read-only frequency counters and compare with datasheets. Read current generator state before any reconfiguration; preserve a known-good output plan. |
| I2C/management | Reference Qsys exposes four controllers: clock generator, QSFP0, QSFP1 and monitor/FRU bus. BOM associates the board with IDT clock (`0x6e`), temperature sensor (`0x4c`), PCIe buffer (`0x6a`), EEPROM/FRU (`0x51`), current monitor (`0x41`), and QSFP EEPROMs (`0x50`, one per bus). | **CONFIRMED pad levels on our card:** input-only sampler saw IDT N7/P7 high and monitor AW26/AV26 low in all 64 samples. The IDT `0x6e` pointer-zero read ACKed write address and pointer but NACKed read address (`0xcf`). An FPGA-side passive trace exposed a short SCL-low phase before the ninth clock; adding the required low period fixed that waveform, but one repeated read still NACKed `0xdd` (`0xc17e00cf`). No data byte was received. Recovered reference firmware and Quartus HAL use this repeated-start read pattern, but successful device communication on our card remains unconfirmed. **COMMUNITY-CONFIRMED on a separate LiteX test card only:** IDT and QSFP buses 0–2 worked; monitor pins AW26/AV26 (LiteX bus 3) remained low and produced false ACKs. The workbook, QSF and LiteX port disagree on bus numbering; QSFP SCL/SDA labels also disagree. No write or monitor-bus transaction has been performed on our card. | Use passive FPGA capture for live-card evidence; use the spare board for unpowered continuity tracing around U74/JP1. Keep the low monitor pair input-only. Do not write clock, buffer, FRU EEPROM or QSFP control registers. |
| Temperature and power monitoring | Community BOM lists U5 as a TI remote/local temperature sensor at `0x4c` and U38 as an INA219 shunt/power monitor at `0x41`; the board power section also lists FPGA DC/DC control, regulators and a 12-V hot-swap controller. | **COMMUNITY-CONFIRMED:** BOM component/address claims only. **UNKNOWN on our card:** fitted identities, INA219 shunt/rail and whether it measures total card input, monitor-bus access, calibration, readings, power sequencing and safe limits. | Resolve the monitor/FRU bus electrical state and routing before transactions. Then read documented monitor registers, identify and calculate the shunt calibration, map the measured rail, and compare with an external meter. Do not alter regulator or hot-swap configuration. |
| LEDs, reset, GPIO and board straps | The recovered reference maps PCIe debug and DDR calibration states to LEDs; the community BOM notes an undocumented jumper block `JP1`. | **Measured:** LED0 visibly responds to BAR0 PIO. PCIe PERST/reset inputs and lane state were observable in prior probes. **Unknown:** full LED map, jumper purpose, GPIO/presence/fault pins and all reset interactions. | Use one-pin-at-a-time compiled probes and the recovered pin workbook; correlate with passive measurements and visible behavior. Photograph jumpers and trace connections before moving anything. |
| USB/JTAG/UART | FT232H is listed; board has internal USB J3, external USB CN1, JTAG header J5, and a TI USB 2.0 mux U75. | **Measured:** one FT232H interface is visible to Linux and Quartus JTAG; Stratix V ID reads correctly. **Unknown:** exact J3/CN1 mux routing, whether UART/FIFO is used, and whether the mux select is controlled by FPGA, strap or external host. | Trace archived USB/JTAG pin notes and FTDI configuration. Observe USB enumeration at each connector/mux state; inspect U75 select wiring from pin map/continuity without driving unknown pins. Avoid changing FTDI EEPROM/VID/PID. |
| Board mechanics and thermal path | PCIe x16 card with heatsink; two QSFP cages. BOM does not define a tested fan curve or operating limits. | **Unknown:** heatsink contact, airflow direction, fan requirement, component temperatures under FPGA/DDR/QSFP load, and safe sustained power. | Inspect exact card and heatsink, record board revision/labels, use temperature telemetry plus external thermocouples/IR where safe, and increase load incrementally. Do not run DDR or QSFP stress until airflow is established. |

## What we can reverse engineer without a schematic

The remaining work is tractable in layers. The preserved community material
already includes a board BOM, FPGA-I/O spreadsheet, DDR3 pin-recovery project,
factory `.jic` and extracted 32-MiB NOR image, Quartus QSF/Qsys/RTL, SignalTap
sessions, and a small Nios management program. These are evidence and starting
points, not proof that our exact revision is identical.

1. **Offline design archaeology:** compare reference and later commits/QSFs;
   build a net-to-pin database for PCIe, DDR, QSFP, clocks, I2C, LEDs and reset;
   inspect Qsys address maps and generated RTL; hash and analyze the community
   factory image without programming it.
2. **Safe live inventory:** record package/PCB markings; read PCIe config and
   link state; capture JTAG ID; read only known-safe temperature/current,
   oscillator identity, FRU and QSFP module identification after the I2C buses
   are mapped. Keep read-only and configuration-changing transactions clearly
   separate.
3. **Small FPGA probes:** add explicit status registers for reset, clock,
   transceiver and memory calibration; use a simple LED/PIO as a known-good
   control; test one subsystem at a time. Maintain a known-good SOF and load
   volatile images only.
4. **Subsystem tests:** PCIe BAR0, BAR2 register map, isolated DMA; DDR
   calibration and memory patterns; clock frequency/lock; QSFP module detect,
   PRBS/loopback and external link; management bus reads; thermal/current
   monitoring. Each test should state its preconditions and what it can damage
   before touching hardware.
5. **Physical reverse engineering:** use board photos, pin spreadsheets,
   connector standards, package markings, passive continuity and carefully
   planned powered measurements to resolve unknown nets and component roles.
   High-speed differential pairs require FPGA/SerDes evidence; a continuity
   beep alone cannot establish lane direction, polarity or functional routing.

### Historical 40GbE integration

Reference commit [`eb6a54f1`](https://github.com/j-marjanovic/pp-sp-reference-design/commit/eb6a54f1e5d1f8b29ba86476549fb79593fdecce) (2020-10-10, “Add 40G Ethernet MAC”) contains an active four-lane QSFP0 interface, a generated 40GbE MAC/PHY and PLL, transceiver reconfiguration through Qsys, timing constraints and a SignalTap session. It uses `CLK_R_REFCLK5` (T7/T6) as the MAC reference and constrains it to 1.551 ns. A later commit, [`4b3b1399`](https://github.com/j-marjanovic/pp-sp-reference-design/commit/4b3b1399cb4ed3771b9e69b3d45940907733ad8c), changes the reconfiguration interface count from 16 to 8 and removes the second cage's reconfiguration wiring, explicitly narrowing the design to one QSFP+. The software reads a module EEPROM at address `0x50`, checks MAC/PHY version and scratch registers, and reports serial/core clocks, TX PLL lock, per-lane RX CDR lock and PCS hardware errors. The MAC's client TX stream is tied to zero, so the recovered source itself does not generate test packets.

A separate contemporaneous [part 4 report](https://j-marjanovic.io/stratix-v-accelerator-card-from-ebay-part-4.html) from the same Storey Peak board series records a working 40-Gb/s full-duplex link to an Intel X710, successful identification of a Mellanox 670759-B23 cable through QSFP EEPROM at `0x50`, four-lane EyeQ eye scans and a host-originated ARP packet captured at the FPGA MAC. The author says the transceiver used the on-board 644.53125-MHz oscillator and MAC client clock at 312.5 MHz. This is **COMMUNITY-CONFIRMED on the author's card**, not a measurement on ours. It proves a useful target and confirms RX operation; it does not show FPGA-originated Ethernet frames, a quantified BER, the physical cage's left/right identity, or repeatability on our card. It also does not establish that the historical design can be rebuilt with Quartus 25.1.

The logical cage/I2C correspondence is not safe to infer from names: the `eb6a54f1` function called `qsfp0` opens `I2C_QSFP_1_NAME`, whereas the latest preserved `main.c` initializes `qsfp0` with `I2C_QSFP_0_NAME`. QSF and workbook pin labels also conflict. The QSF has no identifiable assignments for module-present, module-select, reset, low-power or interrupt signals. See [PIN_MAP](PIN_MAP.md#qsfp-data-lane-assignments-and-candidates). Historical software also pulses MAC reset and performs IDT reads; do not replay those operations as an initial read-only check.

The same QSFP pin analysis yields a useful lower-risk first cable goal: a standard DAC can join the two cages as a physical TX-to-RX path if both four-lane transceiver groups are active in the FPGA. The pin-recovery issue maps the groups to channels R10–R13 and R14–R17, but only the first group's data assignments were active in the recovered MAC design. The board has one identified QSFP reference-clock input (T7/T6, `REFCLK5R`); Intel documents clock-network access from a dedicated reference-clock pin to transmitter PLLs on the same side of the device. This suggests shared clocking may be possible for both cages, subject to Quartus 25.1 validation. A PRBS/BER-counter test between the two groups can use the DAC without buying an external 40G NIC, but that test is not yet designed or run.

A separate [QSFP-HDMI repository](https://github.com/carlosedp/QSFP-HDMI) contains a Storey Peak QSFP-to-HDMI/UART breakout concept. Its README explicitly says the hardware was not tested or manufactured. This is evidence that the connector has been considered as a general-purpose high-speed I/O breakout, not evidence that the board or any video path works. It may be useful if a later goal calls for a custom adapter instead of an Ethernet link.

### Dual-QSFP transceiver template

The newer [Plugcat Storey Peak example](https://github.com/SuperSodaSea/Plugcat/tree/10e7b307d3e716ac54a194326dd90ddf8923eb39/QSFP-HDMI-OUT-NB7NQ621M/examples/Storey-Peak)
provides the closest reusable two-cage transceiver structure found so far. Its
top-level instantiates two four-channel Stratix V Native PHY TX groups, feeds
the same board QSFP reference clock to both, and includes per-cage I2C plus
pin-assignment Tcl. It can inform our HDL/IP wrapper and channel constraints.
It is an HDMI output design: `rx_enable` is zero, the lane rate tops out at
5.94 Gb/s, and there is no receive PRBS/BER path. It therefore does not show
that the card can carry a 40G link.

The design must not be loaded unchanged. It writes the IDT8N4Q001 clock
generator at `0x6e` during startup. Its Qsys IP-generation target is
`5SGSMD5K2F40I3L`, while the enclosing Quartus project declares
`5SGSKF40I3LNAC`; both differ from the detected card part
`5SGSMD5K1F40C1`. The repository lists a Storey Peak board as verified, but
that is **COMMUNITY-CONFIRMED** and has no independent test log in our corpus.
No Quartus 25.1 generation/build or live-card test has been run from this
source. Our candidate is to adapt its two-cage Native PHY structure, resolve
the exact target part, add RX and PRBS/error counters, and expose controls and
status through the proven PCIe endpoint while keeping board-control writes out
of the base diagnostic image. Source hashes and paths are in CORPUS (not published: private source-corpus inventory (local paths); sources are cited in evidence/external-acquisitions.tsv).

## Strongest existing source material

- [Storey Peak resource repository and board overview](https://github.com/ruurdk/storey-peak)
  and its [BOM](https://github.com/ruurdk/storey-peak/blob/main/BOM.md).
- [Catapult v2 Storey Peak/Pikes Peak reverse-engineering notes](https://github.com/taylor891229/catapult-v2-StoreyPeak-RE)
  and [FPGA-I/O spreadsheet](https://github.com/taylor891229/catapult-v2-StoreyPeak-RE/blob/main/docs/fpga_io.xlsx).
- [Recovered DDR3L pinout work](https://github.com/MorriganR/Microsoft-Catapult-DDR3L-pinout)
  and its accompanying PDF.
- [Preserved Catapult v2 reference design](https://github.com/j-marjanovic/pp-sp-reference-design),
  including top-level HDL, Qsys, Nios management commands, DDR checker and
  SignalTap sessions.
- [Community factory-firmware notes](https://github.com/ruurdk/storey-peak/tree/main/firmware)
  describe `.jic` extraction through Quartus and raw NOR reading with an
  external programmer. The archived 32-MiB image is community-supplied and has
  not been compared against the flash on our card.
- [Corundum board-port issue #213](https://github.com/corundum/corundum/issues/213)
  summarizes the two x8 PCIe links, DDR, QSFP and board variants; it is useful
  context, not an electrical schematic.

The external corpus and its recorded revisions/hashes are indexed in
CORPUS (not published: private source-corpus inventory (local paths); sources are cited in evidence/external-acquisitions.tsv). Use [NEXT_STEPS](../LIMITATIONS.md) for current acceptance work. The documented
I2C naming conflict and board-revision evidence remain relevant to read-only
management and configuration inventory; standalone DDR bring-up is historical. The extracted net/pin
map is in [PIN_MAP](PIN_MAP.md).
