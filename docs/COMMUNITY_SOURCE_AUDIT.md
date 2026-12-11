# Community-source audit from the Catapult v3 README

2026-10-26. Source/evidence review only; no hardware access.

Seed: [tow3rs/catapult-v3-smartnic-re](https://github.com/tow3rs/catapult-v3-smartnic-re/tree/dc125eab3ea1d2c3e4fa62543868977a0142e019).
Its README links six distinct external GitHub repositories.
All six, plus the seed, already exist in our corpus.
Their clean preserved checkouts match upstream default-branch HEAD at this audit.
No repository was reset, updated, rebuilt or executed.

## Coverage

The archive inventories all 282 tracked paths across these seven repositories.
It preserves 165 selected source, worksheet and license files with Git blob IDs and SHA-256 hashes.
Six XLSX workbooks were decoded with Python standard libraries.
Twenty public issue/PR records and 55 comments were acquired; relevant board/tool threads were inspected.
The DDR pin list, project constraints, top-level ports, management software,
adapter schematic, JTAG documentation and relevant issue corrections were examined.
Large binary artifacts and every line of unrelated implementation code were not audited.

The two linked Catapult v2 blogs were also consulted.
Jan Marjanovic's page was retrieved; Occamlab uses our existing archived snapshot.
Twitter threads, OCP documents and unrelated v3 publications are not claimed as a fresh exhaustive review.
This audit covers the README's directly linked repositories, not every repository linked recursively from them.

## Repository results

Revision prefixes below identify full revisions in the archive manifest.
**COMMUNITY-CONFIRMED** means published source/report evidence, not a new measurement on our card.

| Repository | Pinned revision | Useful evidence | Effect on our remaining work |
| --- | --- | --- | --- |
| [pp-sp-reference-design](https://github.com/j-marjanovic/pp-sp-reference-design/tree/15e382ec0663fa666e09633eec353ffcc7b49dcf), redirected from `otma-fpga-bringup` | `15e382ec0663` | FPGA constraints, DDR controller integration, four management buses, open-drain wiring, clock counter, IDT register decoder and PCIe status registers. Author confirms shared Pikes Peak/Storey Peak pinout. | Use as the principal community source for already identified v2 pins. Reuse clock/management definitions before new probing. No top-level QSFP presence/reset/low-power control is supplied. |
| [ocs-tray-mezzanine-adapter](https://github.com/j-marjanovic/ocs-tray-mezzanine-adapter/tree/615f8ecc46d45509489b2cb63000085243fa8d46) | `615f8ecc46d4` | Adapter schematic and README document clock distribution, reset, power and mezzanine I2C. README lists connector rotation, USB-wiring and indicator-polarity mistakes. | Avoid rediscovering adapter-side wiring or copying revA blindly. This is a Pikes Peak adapter, not our Storey Peak PCB schematic. |
| [jtag-quartus-ft232h](https://github.com/j-marjanovic/jtag-quartus-ft232h/tree/b32ebb43c99876d626993135eecd892d43d1b93f) | `b32ebb43c998` | Alternative Quartus bridge, OpenOCD initialization requirement, loader diagnostics and multi-device API discussion. | Existing troubleshooting evidence; no need to infer an unknown board UART route for JTAG access. This audit does not replace our working plugin. |
| [catapult_v2_pikes_peak](https://github.com/wirebond/catapult_v2_pikes_peak/tree/0efd9c53f54791a837aa0937812b7de499ca676b) | `0efd9c53f547` | Component BOM, FPGA workbook, monitor-bus pull-up note and USB/JTAG information. | Reuse component candidates. Preserve worksheet/QSF naming conflicts. WIP factory-output classifications do not identify external GPIO functions. |
| [Microsoft-Catapult-DDR3L-pinout](https://github.com/MorriganR/Microsoft-Catapult-DDR3L-pinout/tree/a7048550b60390934738f3046b84fbb842a55f20) | `a7048550b603` | Earlier DDR package-pin list and DRAM component groupings. | Useful corroboration, not a drop-in constraint file. Missing A6 and duplicate physical assignments require reconciliation; retain our measured working interface. |
| [jtag-mpsse-blaster](https://github.com/tow3rs/jtag-mpsse-blaster/tree/c4ac7853081298bf37a51bc2b623c044a041a9ad) | `c4ac78530812` | Our existing Windows/Linux programmer source; resolved Linux synchronization and Nios-console naming issues. | Reuse documented fixes before investigating hardware. Programmer success does not establish a physical FTDI UART connection. |
| [catapult-v3-smartnic-re](https://github.com/tow3rs/catapult-v3-smartnic-re/tree/dc125eab3ea1d2c3e4fa62543868977a0142e019) | `dc125eab3ea1` | Arria 10/DDR4 board worksheets, headers, I2C software and design examples. | Useful methods and resource index. Its ModPrsL pin, GPIO expander, retimer and header mappings do not identify v2 routes. |

## Findings that change how we investigate

### Reuse the shared v2 source before tracing known interfaces

The reference author explicitly states that the PCIe and OCS variants share the FPGA pinout:
[issue 7 reply](https://github.com/j-marjanovic/pp-sp-reference-design/issues/7#issuecomment-2378456014).
This is **COMMUNITY-CONFIRMED**, with stronger support where our card measurements already agree.
It does not establish every board revision's external routing, component population or operating policy.

The reference QSF supplies clock inputs M23, AF6/AF5, AF34/AF35 and T7/T6;
it also supplies LED and management assignments.
Those are source-backed candidates or already measured interfaces, not unknown pins needing discovery from scratch.
Its top-level clock-counter measurement vector includes the board clock, QSFP reference and both PCIe references.
Reuse this architecture for relative measurements; it does not provide independent absolute calibration.

### Keep measured management directions over conflicting workbook labels

The older workbook calls AB25 SCL/AA25 SDA and AC24 SCL/AB24 SDA.
The reference QSF uses AA25 SCL/AB25 SDA and AB24 SCL/AC24 SDA.
Our successful direction-controlled trials agree with the QSF.
Use the [measured cage map](QSFP_CAGE_MAPPING.md); do not reverse it to match the workbook.
Workbook A/B names do not independently identify our printed NIC/Switch labels.

### Do not copy the old DDR README as complete constraints

**CONFIRMED on inspected source:** its A6 assignment is blank/commented.
The later reference assigns `memory_mem_a[6]` to N25.
The older list assigns B29 to both DQ21 and DQ69, and A28 to both DQ23 and DQ71.
It also lists second-rank control candidates J22, N20 and K22 absent from the later single-rank interface.

The comparison finds 42 matching and 84 different same-index assignments, plus three unmapped extra controls.
Many differences are byte-group/bit permutations; this count does not mean 84 incorrect physical wires.
The retained comparison records physical-pin sets and byte-group relationships separately.
Do not change our qualified DDR mapping from this older list.

### Keep issue corrections with the project

[PR 4](https://github.com/j-marjanovic/pp-sp-reference-design/pull/4)
adds AF39 for the then-named PCIe1 RX5 negative. The current reference retains
AF39 as PCIe2 RX5 negative after port renaming. Compare physical pins as well as historical port names.
[Issue 1](https://github.com/j-marjanovic/pp-sp-reference-design/issues/1)
contains the QSFP channel reconstruction; our prior corpus already records its validation limits.
[Issue 3](https://github.com/j-marjanovic/pp-sp-reference-design/issues/3)
reports four equal oscillator presets on the author's card, already corroborated by our saved clock snapshot.
These are existing inputs, not newly measured card discoveries.

### JTAG UART can work without finding physical UART pins

[jtag-mpsse-blaster issue 2](https://github.com/tow3rs/jtag-mpsse-blaster/issues/2)
reports working Nios execution but missing console output on X930613-001 with Windows/Quartus17.1.
The maintainer attributes it to VID/PID text in the cable port name.
The maintainer and reporter confirm the fix in version1.0.2.
This is **COMMUNITY-CONFIRMED tool behavior**, not a new console test on our host.
A future Nios console failure should be checked against this issue before tracing board pins.
Physical FTDI UART routing remains a different, unresolved question.

### Keep the v3 presence pin out of v2 constraints

The v3 workbook labels AG15 `ModPrsL`; it also identifies U55 as PCA9535.
The v2 reference top-level exposes QSFP I2C and serial groups, but no named presence/reset/low-power control.
No v2 presence route was established by the inspected sources.
The v3 assignments cannot close that gap on our Stratix V card.

## What still requires new evidence

This source set does not establish our remaining module sideband routes,
remote-diode location, total-card power coverage, U74 connections or complete clock-enable routing.
It also cannot supply our sustained DMA measurements, runtime retirement results or cold-boot acceptance.
Continue targeted source review against named questions, then use bounded hardware experiments where evidence ends.
The [knowledge-gap map](../manual/23-knowledge-gaps.md) now points to this completed source audit before live pin experiments.

## Reproduction and limits

Archive: `<corpus>/docs/community-source-audit-20261026/`.
Revision report (internal record, not published),
source manifest (internal record, not published),
DDR comparison (internal record, not published).

Original source/license bytes are preserved unchanged.
Worksheet text and comparisons are derived outputs. No upstream build script or notebook was executed.
`check-revisions.py` performs public read-only network requests through Git.
`check-issues.py` fetches public issue/PR text and comments without posting.
`preserve-sources.py` reads pinned Git objects and decodes worksheets.
`verify.py` checks the retained evidence offline. `SHA256SUMS` identifies archive members.
No hardware, Quartus build, simulation, driver change or full `make check` was needed.
