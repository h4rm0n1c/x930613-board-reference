# X930613-001 board reference

Reference manual, board-support RTL and host tools for the Microsoft X930613-001 FPGA card.
The card is also called Catapult v2 or Storey Peak.
It carries an Intel Stratix V 5SGSMD5K1F40C1, 4 GiB of DDR3 with ECC and two QSFP cages.

This repository records one development card.
Every result has an evidence label and a dated record.
The project is not affiliated with Microsoft or Intel.

> **Experimental release.** This is research engineering on one card, published as is. It is not a qualified product.
> PCIe with the settings this release builds is only partly working: the link trains at Gen2 x2, not x8 (see below).

This is a reduced release.
It does not contain facts decoded from the card's factory configuration image or material derived from Microsoft software.
It also does not contain results that depend on a modified Quartus fitter, or Quartus benchmarking and characterisation results.
[LIMITATIONS.md](LIMITATIONS.md) states what this removes.

## Status

| Capability | Status | Evidence |
| --- | --- | --- |
| JTAG and volatile configuration through the on-card FT232H | Hardware-demonstrated | [Validation](VALIDATION.md), claim `board-jtag` |
| PCIe Gen2 x8 and Gen3 x8 on hard IP X0 in a full x16 slot | Hardware-demonstrated, one card, with six transceiver settings and a Gen3 equalisation table decoded from the factory image (published in chapter 05) | [Chapter 05](manual/05-pcie.md) |
| PCIe platform image from this repository, hard IP X0, card transceiver settings (`make platform-build`) | Build-verified. On the card (one load, 2026-12-14): trains and enumerates at **Gen2 x8** and holds 60 s. BAR, MMIO, DMA, Gen3 and repeatability UNTESTED | [Record](evidence/2026-12-14-card-settings/findings.json) |
| PCIe on hard IP X0 with Quartus default transceiver settings (`CATAPULT_PCIE_XCVR=quartus`) | Build-verified. On the card (one load, 2026-12-12): trains and enumerates at **Gen2 x2**, not the built x8; held 60 s. Link width UNRESOLVED; BAR, MMIO and DMA with these settings UNTESTED | [Record](evidence/2026-12-12-default-settings/findings.json), [Limitations](LIMITATIONS.md) |
| DDR3 calibration, ECC reporting and page retirement | Hardware-demonstrated, one card | [Chapters 07 and 08](manual/07-memory.md) |
| QSFP raw lanes, PRBS soak and DAC packet loopback | Hardware-demonstrated, one card | [Chapter 09](manual/09-network.md) |
| Temperature, FRU, clock and management bus reads | Hardware-demonstrated, one card | [Chapter 10](manual/10-management.md) |
| Platform control, events and retirement logic | Simulation-demonstrated | `make sim` |
| DMA on the card | Hardware-demonstrated, one card: Gen3 x8 GoblinDMA 2,850 MB/s host to card and 3,496 MB/s card to host. The DMA images came from an unpublished image builder and are not buildable from this release | [Validation](VALIDATION.md), [Limitations](LIMITATIONS.md) |
| Simultaneous packet and DMA traffic | Not qualified | [Limitations](LIMITATIONS.md) |
| Persistent boot images and flash writes | Out of scope | [Chapter 11](manual/11-flash.md) |

"Hardware-demonstrated" means a measurement on one card, with the record named in [VALIDATION.md](VALIDATION.md).
"Simulation-demonstrated" means a host simulation that you can repeat with this repository.
"Build-verified" means a compile and timing result from this repository. It is not a card measurement.

## Start here

1. Read [the safety chapter](manual/02-safety.md) before you power or load the card.
2. Read [the hardware requirements](HARDWARE_REQUIREMENTS.md).
3. Run `make check` on a host without the card.
4. Read [BUILD.md](BUILD.md) before you compile a card image.

`make check` runs the documentation checks, the Python host tests and the simulations.
It does not program hardware, load a driver or touch a PCIe device.

## Repository map

| Path | Content |
| --- | --- |
| `manual/` | Curated reference manual; chapters 00 to 32 |
| `docs/` | Interface contracts, pin map, card dossier and dated engineering records |
| `evidence/` | Claim register and dated findings; images appear as SHA-256 values only |
| `hardware/` | Board-support RTL, constraints, Qsys component definitions and probe designs |
| `host/` | Linux lab control driver and udev rules |
| `scripts/`, `tests/` | Build, simulation, reader and test programs |
| `tools/` | Repository checks |

Some records are design history.
They describe card images that you cannot rebuild from this repository.
[BUILD.md](BUILD.md) separates the buildable platform components from the documentation-only material.

## Related repositories

| Repository | Content |
| --- | --- |
| [goblindma](https://github.com/h4rm0n1c/goblindma) | PCIe DMA engine and host library that run on this platform |
| [x930613-pr-shell](https://github.com/h4rm0n1c/x930613-pr-shell) | Partial reconfiguration shell for this card (experimental, simulation release) |
| [fpga-av1-encoder-research](https://github.com/h4rm0n1c/fpga-av1-encoder-research) | AV1 encoder research that targets this card (experimental) |

## Documents

| Document | Purpose |
| --- | --- |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Block diagrams of the card and the platform |
| [BUILD.md](BUILD.md) | Build procedure, buildable components and documentation-only material |
| [DEPENDENCIES.md](DEPENDENCIES.md) | Toolchain and dependency manifest |
| [TESTING.md](TESTING.md) | Host tests, simulations and hardware procedures |
| [HARDWARE_REQUIREMENTS.md](HARDWARE_REQUIREMENTS.md) | Host, slot, cooling and cable requirements |
| [VALIDATION.md](VALIDATION.md) | Validation matrix by evidence class |
| [LIMITATIONS.md](LIMITATIONS.md) | Known limitations, material outside this release and open work |
| [PROVENANCE.md](PROVENANCE.md) | How the material was produced, including the factory-image decode, and what is held back |
| [PUBLICATION_RECORD.md](PUBLICATION_RECORD.md) | Corrections to earlier private records and release preparation |
| [NOTICE.md](NOTICE.md), [LICENSE](LICENSE) | Licences and third-party notices |

## Licence

Original RTL and hardware build inputs use CERN-OHL-P-2.0.
Software and scripts use BSD-2-Clause.
The Linux driver uses GPL-2.0-only.
Documentation and evidence records use CC-BY-4.0.
`REUSE.toml` gives the licence of each file.
See [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md).

## Citation

Cite this work with the metadata in `CITATION.cff`.
