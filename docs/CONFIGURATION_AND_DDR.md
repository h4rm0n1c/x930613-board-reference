# Configuration and DDR3 reconstruction

Status: offline/source inventory, 2026-10-12. This note separates observations
from the live card from community artifacts and from plans. No flash or EEPROM
was read or written on the live card during this work.

This is the dated reconstruction record. Current DDR capacity, qualification,
page-exclusion and payload evidence is in [STATUS](../VALIDATION.md); later passes
supersede this record's early-test limitations without establishing live flash
ownership or persistent-image recovery.

**CONFIRMED by user visual inspection:** the installed card and spare board use
Hynix `H5TC4G83BFR-PBA` DRAM chips. The `-PB` grade's 800-MHz maximum DDR clock
is confirmed for the installed card.

## FPGA configuration path

**Unit clarification,2026-10-21:** the shared Storey/Pikes Peak diagram labels
configuration flash256 **Mb** (megabits), equivalent to32 MiB. This agrees with
our33,554,432-byte duplicate backups. It is separate from the I2C FRU EEPROM.
Shared-platform evidence (internal record, not published).

**2026-10-18 live readback:** onboard USB/JTAG plus the shipped volatile SFL
now reads the complete 32-MiB NOR. Two independent Examine operations produce
byte-identical JIC and raw dumps; both image regions pass all 43,436 block CRCs.
This supersedes the earlier unknown readback route below. Exact flash suffix,
image-selection roles and the b100-model/b101-enumeration discrepancy remain
open. No persistent programming was requested. See the
[live backup record](ENGINEERING_2026-10-18_FLASH_READBACK.md).

**2026-10-18 follow-up:** the archived raw dump and JIC payload are now proven
byte-for-byte equivalent after per-byte bit reversal, and both configuration
streams decode with all 21,718 block CRCs passing per image. This supersedes
the earlier artifact-equivalence uncertainty below, while live flash identity,
ownership and compatibility remain unknown. See the
full offline result (internal record, not published).

**CONFIRMED on our card:** the onboard FT232H/JTAG path identifies the Stratix
V as `029070DD`; Quartus 25.1 can load a `.sof` into volatile SRAM, and the
PCIe1 test endpoint operates after that load. This proves the JTAG configuration
path for SRAM images. It does not tell us how the card is configured at cold
boot, which image is in its NOR, or whether a recovered community image matches
this board revision.

**COMMUNITY-CONFIRMED source evidence:** the Storey Peak BOM identifies U2 as a
Micron 256-Mbit serial NOR (`25Q256A 83C40`). The factory-firmware README says a
different community card was read with a CH341A/flashrom and labels its 32-MiB
raw image `N25Q256A83E40.bin`. The raw file is 33,554,432 bytes and has SHA256
`cd5f7f235a4821fd48a5da029291c69df5fe40be0b924f785380ecb278cf8274`.
The BOM and image suffix differ; neither establishes the marking or contents on
our card.

The associated `factory_fw.jic` is 33,554,686 bytes, SHA256
`4ff5e19dfb045f1b4da0b9e8e06bf76d045255bd60f42b1db7841c67372b58ad`.
This release does not analyse the contents of either community file.

There is a further source mismatch: the archived generated-file template in
the `otma-pin-re` submodule at
`scripts/gen_bitstreams/conv_to_jic.cof.template` names
`EPCQ256` and `5SGSMD5K1` as configuration and flash-loader devices, while the
community BOM/raw-dump notes name a Micron N25Q256-class chip. Treat the template
as an example of a JTAG indirect-configuration workflow, not an exact recipe for
our card. No verified source establishes the live card's configuration scheme,
flash-loader compatibility, boot image or recovery route. The persistent
programming target remains out of bounds; the next useful work is to reconcile
the read-only source evidence and prepare a reviewed, read-only identification
or dump procedure that preserves the known volatile recovery path.

## Reference DDR3 interface and controller

The archived reference QSF at Storey Peak reference-design revision
`15e382ec0663fa666e09633eec353ffcc7b49dcf` contains 127 `memory_mem_*`
package-pin assignments plus `oct_rzqin` at package pin B34. It groups the 72
DQ signals into nine
8-bit slices; each slice has one differential DQS pair and one DM signal. It
also assigns 16 address bits, 3 bank-address bits, and the single-rank command,
clock, reset and control signals. The full machine-readable table is generated
into ignored build output:

```sh
make reference-ddr-pinmap
```

Output: `build/reference-ddr-pinmap.csv`. The extractor checks for all 72 DQ,
nine DQS pairs, nine DM signals, all 16 address bits, all 3 bank bits, the
required control pins, and unique signal/package-pin assignments. These are
**COMMUNITY-CONFIRMED QSF pin assignments**, not electrical confirmation on our
card. They have not been compared to a
manufacturer schematic or measured on our board.

The same QSF applies SSTL-135 to the DDR interface and specifies calibrated
parallel 40-ohm input and series 40-ohm output termination on the DQ nets. The
legacy EMIF Qsys instance says:

| Setting | Archived value | Meaning / caveat |
| --- | --- | --- |
| EMIF component | `altera_mem_if_ddr3_emif`, version 19.1 | Quartus 25.1 substitutes its 25.1 IP during generation. |
| Data width / DQ per DQS | 72 / 8 | Nine byte lanes, consistent with nine x8 devices in the community BOM. |
| Row / column / bank bits | 16 / 10 / 3 | Archived geometry, not independently verified on our card. |
| Reference clock | 125 MHz | Qsys connects the `clk_125` source to the EMIF PLL reference. |
| Memory clock | 800 MHz | EMIF `MEM_CLK_FREQ`; this is the DRAM clock, corresponding to 1600 MT/s DDR. |
| Device maximum clock | 1066.667 MHz | EMIF `MEM_CLK_FREQ_MAX`; exceeds the installed `-PB` speed grade's 800-MHz maximum. The probe corrects it to 800 MHz. |
| Voltage / vendor | 1.35 V DDR3L / Hynix | User visually confirmed `H5TC4G83BFR-PBA` on the spare board and confirmed the installed card uses the same chips. The community BOM's `HSTC4G83BFR` appears to be a transposition. |
| Ranks / DIMMs | one / one | Discrete soldered memory, represented by the legacy IP as one DIMM/rank. |
| Calibration / ECC | Quick / ECC enabled with auto-correction enabled | Calibration and initialization passed on our card. A four-word read/write/compare also passed with no ECC error reported. ECC correction, broad data integrity and capacity remain untested. |
| Device model | `MISSING_MODEL` | The installed part is user-confirmed as `H5TC4G83BFR-PBA`, but Qsys has no named part preset. Quartus 25.1 has no named H5TC4G83BFR preset; its EMIF Tcl supports a generic Hynix discrete-device configuration. The isolated 25.1 probe emits a QIP with the device maximum corrected to 800 MHz. The calibration image built and passed on-card initialization using the reference pin assignments. This does not establish broad memory data integrity, ECC behavior, capacity or sustained thermal operation. |

The user-confirmed H5TC4G83BFR-PBA is a 4-Gbit x8 DDR3L device, consistent with the
reference 16-row / 10-column / 3-bank geometry and nine-device 72-bit ECC bus.
The archived DDR pin-recovery README also names `H5TC4G83BFR-PBA`. SK hynix's
datasheet identifies the `-PB` speed bin for DDR3L-1600, which corresponds to
an 800-MHz clock. The reference EMIF's `MEM_CLK_FREQ=800`,
`MEM_TCL=11`, and 13.75-ns `tRCD`/`tRP` match that operating point. However,
its `MEM_CLK_FREQ_MAX=1066.667` exceeds the `-PB` maximum and must not be
carried into a new design. The isolated build probe sets the generic model's
maximum to 800 MHz. DDR initialization/calibration, a four-word ordinary
read/write/compare, a 64-KiB walking-one/zero test and 27 sparse address points
through bit 25 have passed on our installed card. The first full-span streamed
write/read test failed after initialization. LED diagnostics narrowed the first
failure to byte range `0x78000000`–`0x78ffffff` (16 MiB). The focused seed-0 fit
had negative DDR-core hold slack. Seed 1 also had fast-corner hold violations
(-0.043 ns at 85 C and -0.039 ns at 0 C); neither image was loaded. Seed 2
passed all four timing corners (minimum DDR-core hold slack +0.017 ns) and was
loaded to FPGA SRAM over volatile JTAG. The read-only probe reported an ECC
interrupt at word `0x01e267f5`, byte address `0x7899fd40`, after calibration and
initialization succeeded. The captured expected and sampled 512-bit values
differed, while raw ECC status was zero. Reloading and rerunning the same image
reproduced the identical failure record. Because the current scan records the
current word when the controller interrupt arrives, this localizes the
failure but does not yet prove a specific DRAM cell, byte lane or compare-only
fault. The captured observed data has two identical 256-bit halves. Icarus and
Verilator simulations verify compare-mismatch, ECC,
read/write-timeout record paths and active upper-lane data in the full-scan
pattern.
Full-span capacity and alias behavior, injected ECC errors, ECC correction and
sustained operation remain unverified.

### BIST first-failure report

The BIST freezes one first-failure record for Virtual JTAG retrieval. Its
26-bit address is in 64-byte Avalon-word units; the Tcl reader also prints the
byte address (`word_address << 6`). It reports progress, expected and observed
512-bit data, ECC status, and calibration state. Failure codes are 1=compare
mismatch, 2=ECC, 3=calibration, 4=write timeout, and 5=read timeout; 0 means no
failure was recorded. The 1090-bit record is divided across three probes to fit
Quartus 25.1's 511-bit per-probe limit. The Quartus 25.1 inventory exposes
these instance names as `_low`, `_mid`, and `high`; query the inventory before
opening/locking the device. In this version `device_lock` makes the probe
inventory return invalid widths and causes `read_probe_data` to fail, so the
read-only script deliberately does not lock the JTAG device. A live read on
this card has now confirmed probe discovery, wide-value reassembly and output.
The reader's codec also has a host-side 1090-bit round-trip test.

The pin extractor also verifies `oct_rzqin` at B34, the DDR OCT calibration
input. The reference timing file does not create the 125-MHz board clock
because its `create_clock` line is commented out; a new design must constrain
that reference and derive the EMIF-generated clocks before treating timing
reports as meaningful. Altera's [Stratix V UniPHY documentation](https://docs.altera.com/r/docs/683665/current/stratix-v-device-handbook-volume-1-device-interfaces-and-integration/uniphy-ip)
describes this interface as self-calibrating. Our future status interface
therefore exposes initialization, calibration success/failure and ECC status,
instead of treating a mapped Avalon interface as proof of working RAM.

The 2021 DDR pin-recovery repository contains `ddr3_s5_catapult.pdf`; its
revision is `a7048550b60390934738f3046b84fbb842a55f20`. The file SHA256 is
`d8d2de2cf8c60784c4961b21f5962f4b674b3a27f054728d95fa47aeeda4a39c`. Its
README explicitly describes Pikes Peak and provides a hand-written pin table.
That table is internally inconsistent: it declares a 14-bit address vector
but lists A14/A15, omits A6, and assigns package pins B29 and A28 to two DQ
signals each. It also disagrees with the Storey Peak QSF's DQ-to-lane grouping.
Do not use the README table as a wiring authority.

The QSF remains the strongest
available complete signal-to-pin map for Storey Peak, still **UNVERIFIED on
our physical board**. The LiteX-Boards Storey Peak platform added in commit
`9bce470` (merged August 25, 2026) transcribes the same QSF DQ byte groups,
but explicitly says DDR has not been verified on hardware; it is not an
independent routing confirmation. Its platform also assumes a passive heatsink
with forced 200 LFPM airflow. The remaining independent check is a
board-specific schematic/netlist or trustworthy factory design evidence that
ties every DQ bit to its DQS/DM lane. The user confirmed forced airflow is
adequate; bounded volatile calibration is now being used to test the reference
map on this card.

### Calibration-image build result

`make reference-ddr-calibration-build` now completes with Quartus 25.1:
Qsys generation, synthesis, fitter, assembler and static timing all pass using
the isolated 800-MHz EMIF setup and reference Storey Peak pin assignments.
The `.sof` is an ignored build artifact and was loaded in volatile-only JTAG
mode on 2026-10-12. The fit
shows no unassigned DDR/OCT pins and the static timing report has no EMIF
setup/hold violations. This is evidence about the software implementation
only. It does not establish independent physical pin tracing, ECC operation
or usable memory capacity. The calibration-only image reports init done and
calibration success on LEDs, confirmed by the user; calibration failure is
off. This is **CONFIRMED on our card** for DDR initialization/calibration.
The calibration-only image tied Avalon reads and writes off. A separate
four-word scratch BIST passed on-card: the user confirmed LED0 off and LEDs 1–3
on, confirming those four words read back correctly with no ECC error reported.
A 64-KiB walking-one/zero BIST has since passed on-card: the user confirmed
LED0 off and LEDs 1–3 on, covering all 512 data-bit positions with no reported
comparison or ECC error. A 27-point sparse one-hot address test also passed,
including address bit 25 (the 2-GiB byte offset). A full-span address-signature
and March C− test has now completed across all 4 GiB. It found four mismatching
read words and ECC indications, all in `0x70000000`–`0x7fffffff`; the card has
therefore demonstrated the full address traversal but not clean or reliable
usable capacity. The latest result and evidence limits are recorded in
[STATUS](../VALIDATION.md) and [VALIDATION](../VALIDATION.md).

### Quartus 25.1 compatibility result

`make reference-qsys-probe` archives the clean compatibility copy at revision
`15e382ec0663fa666e09633eec353ffcc7b49dcf` into an ignored `build/` directory
and runs Qsys generation only. Run evidence is in
`build/reference-qsys.LAAlpu/qsys-generate.log`. Quartus 25.1 recognized and
parameterized the 19.1 DDR3 EMIF using its 25.1 component, but full system
generation failed because legacy Nios II and both legacy Stratix V PCIe HIP
components are unavailable. Qsys also reports port-width errors associated
with those unavailable Nios/PCIe components and an unconnected EMIF
`pll_sharing` conduit. It produced no trustworthy complete system QIP. This
proves the EMIF component exists in Quartus 25.1 and accepts enough of the
legacy declaration to parameterize; it does not prove a standalone EMIF build,
successful timing closure, or hardware operation.

Quartus 25.1's installed `common/misc/outdated_ip/altera_mem_if_ddr3_emif.odip`
marks this IP as outdated and describes an optional upgrade path. The partial
Qsys result contained no generated synthesis QIP for the complete design. We
must therefore treat 25.1 IP regeneration and implementation as an unresolved
build step, even though the component is discoverable.

An isolated, build-only probe is reproducible with
`make reference-ddr-emif-probe`. It retains the reference clock source, DDR
EMIF and community memory checker, exports the memory/OCT/status and checker
control interfaces, clocks the checker in the EMIF AFI clock/reset domain, and
removes the legacy Nios and PCIe modules. Qsys inserts bus adapters between
the checker and the EMIF Avalon interface for address, burst-count and response
width differences. It changes only the generic EMIF
maximum clock from the legacy
1066.667 MHz to 800 MHz, matching the community-reported `-PB` speed bin.
Quartus 25.1 completes Qsys generation and emits
`synthesis/system.qip`, including the Stratix V DDR PHY and calibration
sequencer. The log has no errors, but warns that the exported checker
AXI4-Lite control interface lacks its associated clock/reset exports. A
top-level controller must therefore be added in the AFI clock domain or behind
a correctly clocked bridge before this checker can be controlled. The minimal
probe also leaves ECC interrupt, read-data error and PLL-sharing conduits
unconnected. It warns that Quick mode is not timing accurate for simulation.
This verifies IP generation only: it does not
verify EMIF timing closure, fitting, pin placement or DDR calibration. Generated files
and the full log remain under an ignored `build/reference-ddr-emif.*/`
directory.

The reference timing file sets the PCIe and QSFP clocks and derives PLL clocks,
but its 125-MHz `create_clock` is commented out. The reference build also
selects a 23-mm heatsink with 200 LFPM airflow as its power-estimator cooling
preset. Calibration and a full-span test interface are now present. The
full-span test completed address-signature and March C− passes with ECC
enabled, but found four mismatches in one 256-MiB region. A focused repeat
logged all four events at three unique words in region 7. Read-only controller
CSRs confirmed four DBE events. A subsequent 666.667-MHz repeat still produced
the same four DBEs and reported 68 SBE events. The earlier 800-MHz count of 74
included one unrelated debug read. Generated RTL resolves the error-address
mapping to the BIST's 64-byte word-address space; the latest address maps to
byte offset `0x7ffbed80`, but its event type remains unknown. The controller
exposes no syndrome register. Longer retention/stress behavior and verified
logical-to-physical DQ mapping remain open; see [NEXT_STEPS](../LIMITATIONS.md).

## Source provenance

- [Storey Peak BOM](https://github.com/ruurdk/storey-peak/blob/93b77fbe34628c8b00d33e6b389619512732fa04/BOM.md) and [firmware directory](https://github.com/ruurdk/storey-peak/tree/93b77fbe34628c8b00d33e6b389619512732fa04/firmware): revision
  `93b77fbe34628c8b00d33e6b389619512732fa04`, local path
  `<corpus>/repos/storey-peak/`. SHA256: `BOM.md`
  `7b486255f9a33da693b0328cc5833f454cb7459c85b54d7bf4694901a29a343e`;
  firmware `README.md` `e61931ba7309b8cf288bb8fb467ed956915f20daaf81b78856f02b46aafd3e2c`;
  `.jic` and raw `.bin` hashes are given above.
- [JIC generation template](https://github.com/j-marjanovic/otma-pin-re/blob/a2c9cf0b8010f2c9ace1dd4c1c73e8e1b70a7e89/scripts/gen_bitstreams/conv_to_jic.cof.template): submodule revision
  `a2c9cf0b8010f2c9ace1dd4c1c73e8e1b70a7e89`, local path under
  `<corpus>/repos/storey-peak/otma-pin-re/`, SHA256
  `66a551fc5f6d8f59dc63b2195d386d7b118c4c47d9d50416fb746623bd3ca4ee`.
- [JIC format notebook](https://github.com/j-marjanovic/otma-pin-re/blob/a2c9cf0b8010f2c9ace1dd4c1c73e8e1b70a7e89/scripts/bitstream_analysis/03_jic_format.ipynb)
  and [decompression notebook](https://github.com/j-marjanovic/otma-pin-re/blob/a2c9cf0b8010f2c9ace1dd4c1c73e8e1b70a7e89/scripts/bitstream_analysis/04_jic_decompression.ipynb): same submodule revision and local directory; SHA256 values are respectively
  `b70fc28e97f1138891e8c9fc2307f496d23253c7dcfba61ba403112e77d1dec7` and
  `1c7ddf4039cc5ba23cbc9a4f4b0fb991f7ec4919d38662526b5a29cbe39db6e4`.
- [Reference QSF/Qsys/SDC](https://github.com/j-marjanovic/pp-sp-reference-design/tree/15e382ec0663fa666e09633eec353ffcc7b49dcf): revision
  `15e382ec0663fa666e09633eec353ffcc7b49dcf`, local path
  `<corpus>/repos/pp-sp-reference-design/`.
  SHA256: `otma_bringup.qsf`
  `5af0409719263f24cc1a839b0e419873f3fcadb02113d258896dc3c10633f53a`;
  `system.qsys` `8a3c726632cd9a79f396818e70ebdb8f9c69f2a517a35b442056c69ca301714e`;
  `timing.sdc` `ad623f2435a6299b7e94da1c8f2a6210b04b5ed6d9023d607c1c2383383dd37a`.
- [DDR pin-recovery PDF](https://github.com/MorriganR/Microsoft-Catapult-DDR3L-pinout): revision
  `a7048550b60390934738f3046b84fbb842a55f20`, local path
  `<corpus>/repos/Microsoft-Catapult-DDR3L-pinout/`;
  README SHA256 `b87c91c3168c90f9885e38e7c4203298ecee7fc8d5244a8617e88a65a97709d5`
  (identifies nine H5TC4G83BFR-PBA chips); PDF SHA256
  `d8d2de2cf8c60784c4961b21f5962f4b674b3a27f054728d95fa47aeeda4a39c`.
- [LiteX-Boards Storey Peak support](https://github.com/litex-hub/litex-boards/pull/776):
  board definition at commit `9bce470` (merged 2026-08-25), consulted for its
  explicit DDR verification status, QSF-derived byte groups and airflow
  assumption. Not downloaded into the local corpus; no files modified.
- [SK hynix H5TC4G83BFR datasheet](https://www.alldatasheet.com/html-pdf/1179039/HYNIX/H5TC4G83BFR/733/4/H5TC4G83BFR.html): manufacturer document, revision 1.0 (November 2013), consulted for ordering-code speed bins. The `-PB` grade supports DDR3L-1600; this hosted copy was not added to the local corpus.

No archived external files were edited or copied into this repository.
