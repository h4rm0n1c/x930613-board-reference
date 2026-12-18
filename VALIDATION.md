# Validation

This page is the validation matrix for this repository.
It separates card measurements, simulations, builds, analysis and proposals.
Evidence labels follow the rules in the reference manual, chapter 00.

> Hard IP X0 card results used six transceiver settings and a Gen3 equalisation table decoded from the factory image; chapter 05 publishes them. A platform image built with the Quartus defaults trained Gen2 x2, not x8, in one card load (claim `pcie-x0-default-settings`); the default build with the card settings trained Gen2 x8 in the same seating (claim `pcie-x0-card-settings`). See LIMITATIONS.md.

## Release checks

These checks ran on 2026-12-12 from the release tree, not from the development tree; the card-settings platform build ran on 2026-12-14.
They used no card. Build checks used the unmodified Quartus installation.

| Check | Command | Result | Tool state | Notes |
| --- | --- | --- | --- | --- |
| test | `make test` | PASS | Python 3.13 | 2 s |
| sim-dma-host-pipeline | `make sim-dma-host-pipeline` | PASS | Icarus Verilog 12.0, Verilator 5.032, GCC 14.2 | 28 s |
| sim-platform-allocation-path | `make sim-platform-allocation-path` | PASS | Icarus Verilog 12.0, Verilator 5.032, GCC 14.2 | 35 s |
| sim-platform-control | `make sim-platform-control` | PASS | Icarus Verilog 12.0, Verilator 5.032, GCC 14.2 | 159 s |
| sim-platform-event-cdc | `make sim-platform-event-cdc` | PASS | Icarus Verilog 12.0, Verilator 5.032, GCC 14.2 | 4 s |
| sim-platform-events | `make sim-platform-events` | PASS | Icarus Verilog 12.0, Verilator 5.032, GCC 14.2 | 4 s |
| sim-platform-runtime-retirement-event | `make sim-platform-runtime-retirement-event` | PASS | Icarus Verilog 12.0, Verilator 5.032, GCC 14.2 | 37 s |
| docs-check | `make docs-check` | PASS | Python 3.13 | Run on the final tree, after VALIDATION.md regeneration |
| led-build | `make led-build` | PASS | Quartus Prime Standard 25.1std.0 Build 1129, unmodified (fitter library SHA-256 eec1cd26…) | Worst setup +6.725 ns (slow 900 mV 85 C); 95 s |
| platform-build (defaults) | `CATAPULT_PCIE_XCVR=quartus make platform-build` | PASS | Quartus Prime Standard 25.1std.0 Build 1129, unmodified (fitter library SHA-256 eec1cd26…) | HIP X0 Gen2 x8, Quartus default transceiver settings (no XCVR assignments); worst setup +0.326 ns, hold +0.037 ns; 7,534 ALMs, 32 RAM blocks; 549 s. Card link UNTESTED |
| platform-build (card settings) | `make platform-build` | PASS | Quartus Prime Standard 25.1std.0 Build 1129, unmodified (fitter library SHA-256 eec1cd26…) | 2026-12-14. HIP X0 Gen2 x8 with the six chapter-05 transceiver settings, applied per the fit report; worst setup +0.365 ns, hold +0.042 ns; 7,530 ALMs, 32 RAM blocks. Card: one load trained Gen2 x8 (claim `pcie-x0-card-settings`) |
| driver-build | `make driver-build` | PASS | GCC 14.2, Linux 6.12.90 headers | Module built, not loaded; 2 s |

## Claim summary

| Class | Meaning | Claims |
| --- | --- | --- |
| Hardware-demonstrated | Measured on our X930613-001 card. One card, one host. | 52 |
| Simulation-demonstrated | Host simulation only. Not a card measurement. | 4 |
| Build-verified | Compile, fit or timing result. Not a card measurement. | 8 |
| Offline analysis | Analysis of saved data, models or source. Not a new card measurement. | 5 |
| External source | Vendor, manufacturer or community source. Not our measurement. | 12 |
| Proposed, inferred or open | Not demonstrated. The statement gives the open question or the proposal. | 25 |

`evidence/claims.json` holds every claim with its sources.
A source marked "not published" names a record that this release withholds.
The claim remains because other published evidence or the manual supports its context.

## Hardware-demonstrated

Measured on our X930613-001 card. One card, one host.

| Claim | Label | Context | Statement | Sources |
| --- | --- | --- | --- | --- |
| `pcie-x0-default-settings` | CONFIRMED | card, default settings | The X0 platform image built by this repository with Quartus default transceiver settings (now `CATAPULT_PCIE_XCVR=quartus`) trained and enumerated at Gen2 x2 (built for x8) and held 60 s; one load, 2026-12-12. | [evidence/2026-12-12-default-settings/findings.json](evidence/2026-12-12-default-settings/findings.json) |
| `pcie-x0-card-settings` | CONFIRMED | card, card settings | The X0 platform image built by this repository with the six chapter-05 transceiver settings (`CATAPULT_PCIE_XCVR=card`) trained and enumerated at Gen2 x8 and held 60 s, in the slot and seating where the default-settings image trained Gen2 x2; one load, 2026-12-14. | [evidence/2026-12-14-card-settings/findings.json](evidence/2026-12-14-card-settings/findings.json) |
| `board-jtag` | CONFIRMED | card | Onboard FT232H JTAG and volatile LED configuration operate. | [VALIDATION.md](VALIDATION.md); [docs/TOOLCHAIN.md](docs/TOOLCHAIN.md) |
| `lane-zero-gen2` | CONFIRMED | card | An x8-capable PCIe1 HIP negotiates Gen2 x1 through the user-confirmed lane-0 riser. | [docs/ENGINEERING_2026-10-17_PCIE_CONFIGURATION_AUDIT.md](docs/ENGINEERING_2026-10-17_PCIE_CONFIGURATION_AUDIT.md) |
| `gen2-ddr` | CONFIRMED | card | Native128 helper passes bounded Gen2 host-DDR transfers, eight-page isolation, and 128 full-page iterations. | [docs/ENGINEERING_2026-10-18_GEN2_DDR_NATIVE128.md](docs/ENGINEERING_2026-10-18_GEN2_DDR_NATIVE128.md); [docs/checkpoints/2026-10-18-gen2-native128.json](docs/checkpoints/2026-10-18-gen2-native128.json) |
| `full-memory` | CONFIRMED | card | Full-capacity qualification records faults and startup exclusion; map counts vary between starts. | [docs/CONFIGURATION_AND_DDR.md](docs/CONFIGURATION_AND_DDR.md); [docs/DDR_RELIABILITY.md](docs/DDR_RELIABILITY.md) |
| `unallocated-rejection` | CONFIRMED | card | An unallocated-page 8-byte read returns zero and error 4; a later owned read recovers. | [docs/ENGINEERING_2026-10-17_DDR_UNOWNED_READ.md](docs/ENGINEERING_2026-10-17_DDR_UNOWNED_READ.md) |
| `qsfp-soak` | CONFIRMED | card | Eight logical DAC paths, both directions, PRBS soak and lease expiry/rearm operate. | [docs/ENGINEERING_2026-10-18_QSFP_SOAK.md](docs/ENGINEERING_2026-10-18_QSFP_SOAK.md); [docs/checkpoints/2026-10-18-native80-alltx-dac.json](docs/checkpoints/2026-10-18-native80-alltx-dac.json) |
| `packet-intervals` | CONFIRMED | card | 4352 correct frames pass over 34 active intervals; 33 strict batches pass; one pre-session RX drop remains retained. | [docs/ENGINEERING_2026-10-18_PACKET_BANK.md](docs/ENGINEERING_2026-10-18_PACKET_BANK.md); [docs/checkpoints/2026-10-19-packet-lifecycle-dac.json](docs/checkpoints/2026-10-19-packet-lifecycle-dac.json) |
| `on-die-temperature` | CONFIRMED | card | Ordered on-die temperature readings operate. Later external monitored-rail evidence is recorded separately. | [docs/ENGINEERING_2026-10-17_ON_DIE_TEMPERATURE.md](docs/ENGINEERING_2026-10-17_ON_DIE_TEMPERATURE.md); [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `flash-backup` | CONFIRMED | card | Two full 32MiB readbacks match; parsed raw data has valid CRC blocks. | [docs/ENGINEERING_2026-10-18_FLASH_READBACK.md](docs/ENGINEERING_2026-10-18_FLASH_READBACK.md) |
| `combined-card-pass` | CONFIRMED | card | Gen2x1 combined trial passes1024 packet frames, eight-page DDR isolation and128 full-page integrity iterations with31-34C temperature and clean restoration. Traffic alternates. | [docs/checkpoints/2026-10-19-combined-ready-hardware.json](docs/checkpoints/2026-10-19-combined-ready-hardware.json); [evidence/combined-2026-10-19/hardware-trial-result.json](evidence/combined-2026-10-19/hardware-trial-result.json) |
| `combined-reader-fix` | CONFIRMED | card-and-host-tests | Initial trial rejects16KiB capture before DMA and restores; bounded ABI10/11 reader fix and same-SOF retry pass, followed by complete portable checks. | [docs/checkpoints/2026-10-19-combined-reader-rejection.json](docs/checkpoints/2026-10-19-combined-reader-rejection.json); [docs/checkpoints/2026-10-19-combined-reader-validation.json](docs/checkpoints/2026-10-19-combined-reader-validation.json) |
| `fru-identity` | CONFIRMED | saved-card-data | Checksum-valid FRU identifies Microsoft SPFPGA X930613-001 version2.0; Board Info is absent. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `shared-management-access` | CONFIRMED | card | Host I801 and finite FPGA readers reach U5/U38/U16/U9 on AW26/AV26; riser SMBus omission was resolved by full-slot access. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `external-telemetry` | CONFIRMED | card-and-simulation | Isolated BRD1 publisher passes a finite on-card batch; whole-card PCIe mapping and continuous arbitration remain open. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `monitor-shunt-scale` | CONFIRMED | user-visual-tracing-and-saved-measurement | R416 is nominal1mOhm; applying Ohms law to the saved400uV/12.196V sample gives0.400A/4.8784W on the monitored rail. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `tmp411-status-limits` | CONFIRMED | card | Three TMP411 status samples show BUSY only; saved high/THERM85C, low0C, hysteresis10C, ALERT unmasked and N-factor0. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `qsfp-cage-management` | CONFIRMED | card-controlled-module-presence | NIC uses QSFP0 AB24/AC24; Switch uses QSFP1 AA25/AB25; serial-cage correlation and sidebands remain separate. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `dac-identification` | CONFIRMED | card-eeprom-declarations | NIC module declares Ubiquiti DAC-QSFP28-0.5M A3 with both checksums valid; this is not line-rate qualification. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `clock-snapshot` | CONFIRMED | card | All24 clock registers were read successfully at0x6e on N7/P7. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `pcie-clock-buffer` | CONFIRMED | card-and-user-identification | U9 PI6CEQ20200 indexed block response includes deviceID06 and pin-controlled enabled PLL; full routing remains open. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `health-event-msi` | CONFIRMED | card | Exact ABI07 control driver delivered one vector0 health-event MSI and logged its sequence; no DMA request was issued. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `reload-bar-recovery` | CONFIRMED | card | Volatile reload zeroed endpoint BARs while Linux retained assignments; guarded scoped rescan restored resources and READY. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `bounded-idle-x4` | CONFIRMED | card-sampled-interval-and-user-reported-cause | All121 samples over600s show responsive Gen1x4; the user reports bumping during QSFP removal caused narrowing. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `image-profile-catalog` | CONFIRMED | saved-artifacts-and-prior-card-records | Fourteen retained measured image identities are hash verified; ABI/imageID alone do not identify the SOF. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json); [evidence/2026-10-26/images.json](evidence/2026-10-26/images.json) |
| `passive-observer-boundary` | CONFIRMED | card-and-reviewed-fit | Input-only observer samples565pads using its own2775bit SAMPLE/PRELOAD chain; no EXTEST or analog/continuity conclusion follows. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `boot-msel-capture` | CONFIRMED | 136-retained-card-captures-replayed-offline | MSEL[4:0]=10010 in8 baseline and128 observer samples, verified against owning post-configuration BSDL and original archive hashes. Vendor interpretation is Active Serial/fast POR; no serial-width or POR-time observation claimed. | [evidence/2026-10-26-boot/straps.json](evidence/2026-10-26-boot/straps.json); [evidence/2026-10-26-boot/sources.json](evidence/2026-10-26-boot/sources.json) |
| `factory-config-pin-levels` | CONFIRMED | eight-retained-factory-SAMPLE-captures-replayed-offline | Dedicated nCONFIG AK35 cell18 and CONF_DONE AH6 cell1503 read high in8/8 samples. Board owner, prior reset transitions and nSTATUS level are not established. | [evidence/2026-10-27-reset-power/findings.json](evidence/2026-10-27-reset-power/findings.json) |
| `pcie-full-slot-hip-x0` | CONFIRMED | card-measurement | In the full x16 slot, our images link through hard IP HSSIGEN3PCIEHIP_X0_Y12 and the AV38 transceiver group. Those images also carried six transceiver settings that differ from the Quartus defaults; chapter 05 lists them. | [evidence/2026-11-10-pcie/findings.json](evidence/2026-11-10-pcie/findings.json) |
| `pcie-x0-gen2-x8-hold` | CONFIRMED | card-measurement | Our X0 images held Gen2 x8 for 240 of 240 samples in three independent loads, including a hot JTAG reload without reboot. | [evidence/2026-11-10-pcie/findings.json](evidence/2026-11-10-pcie/findings.json) |
| `pcie-x0-platform-dma` | CONFIRMED | card-measurement | The DDR/DMA platform on X0 reached ready at Gen2 x8 and passed a two-page host-to-DDR-to-host DMA round trip. No long soak was run. | [evidence/2026-11-10-pcie/findings.json](evidence/2026-11-10-pcie/findings.json) |
| `pcie-gen3-x0` | CONFIRMED | card-measurement | Our Gen3 x8 probe on HIP X0 held Gen3 x8 for 240 of 240 samples after a hot JTAG load, with all three equalisation phases complete. No DMA or platform service ran at Gen3. | [evidence/2026-11-11-gen3/findings.json](evidence/2026-11-11-gen3/findings.json) |
| `pcie-factory-gen3-x8-slot` | CONFIRMED | card-measurement | The factory image linked at Gen3 x8 in the full slot of our host. One earlier boot linked at Gen2 x8, with the cause not recorded. | [evidence/2026-11-11-knowledge/findings.json](evidence/2026-11-11-knowledge/findings.json) |
| `pcie-gen3-platform-control` | CONFIRMED | card-trial | Our Gen3 x8 platform image on hard IP X0 reported ready with its control registers read over BAR0. | [evidence/2026-11-12-gen3-platform/findings.json](evidence/2026-11-12-gen3-platform/findings.json) |
| `pcie-gen3-bar0-single-dword` | CONFIRMED | vendor-source-and-card | The Gen3 256-bit Avalon-MM hard IP completes only one-dword BAR0 reads; a wide BAR0 copy stopped our endpoint responding. | [evidence/2026-11-12-gen3-platform/findings.json](evidence/2026-11-12-gen3-platform/findings.json) |
| `pcie-gen3-dma` | CONFIRMED | card-trial | Native Gen3 x8 DMA through Intel's descriptor controller and our gate moved 4 KiB between host memory and an owned DDR page on our card, data intact. | [evidence/2026-11-12-gen3-dma/findings.json](evidence/2026-11-12-gen3-dma/findings.json); [evidence/2026-11-12-gen3-platform/findings.json](evidence/2026-11-12-gen3-platform/findings.json) |
| `switch-cage-modprsl-not-fpga` | CONFIRMED | saved-boundary-scan | Switch-cage module presence does not reach an FPGA user pad. | [evidence/2026-11-12-gen3-platform/findings.json](evidence/2026-11-12-gen3-platform/findings.json) |
| `pcie-gen3-dma-unowned-rejection` | CONFIRMED | card-trial | DMA to a DDR page not allocated to host DMA completed FAILED with error 9 in both directions; the next owned transfer passed. | [evidence/2026-11-12-gen3-dma/findings.json](evidence/2026-11-12-gen3-dma/findings.json) |
| `pcie-gen3-dma-throughput` | CONFIRMED | card-trial | The one-beat DDR target moved 4 KiB at 65 MB/s host to DDR and 34 MB/s DDR to host; PCIe was not the limit. | [evidence/2026-11-12-gen3-dma/findings.json](evidence/2026-11-12-gen3-dma/findings.json) |
| `pcie-gen3-dma-status-words` | CONFIRMED | card-trial | Both descriptor controllers write a status word to host memory on the card; Intel's generated simulation shows neither. | [evidence/2026-11-12-gen3-dma/findings.json](evidence/2026-11-12-gen3-dma/findings.json) |
| `pcie-gen3-gate-startup-quarantine` | CONFIRMED | card-trial | Our first Gen3 DMA image could not admit DMA: its gate reset into quarantine and the hardware never released it. | [evidence/2026-11-12-gen3-dma/findings.json](evidence/2026-11-12-gen3-dma/findings.json) |
| `goblindma-throughput` | CONFIRMED | card-trial | GoblinDMA moved 16 MiB at 2,850 MB/s host to card and 3,496 MB/s card to host with 16 MiB descriptors, data compared, one direction at a time. | [goblindma: evidence/2026-11-16-goblindma/findings.json](https://github.com/h4rm0n1c/goblindma/blob/main/evidence/2026-11-16-goblindma/findings.json) |
| `goblindma-small-descriptors` | CONFIRMED | card-trial | With 4 KiB descriptors GoblinDMA moved 1,222 MB/s host to card and 1,956 MB/s card to host. | [goblindma: evidence/2026-11-16-goblindma/findings.json](https://github.com/h4rm0n1c/goblindma/blob/main/evidence/2026-11-16-goblindma/findings.json) |
| `goblindma-duplex-slowdown` | CONFIRMED | card-trial | With both directions at once, each direction fell to 742-1,097 MB/s; all 12 runs were data-correct. | [goblindma: evidence/2026-11-16-goblindma/findings.json](https://github.com/h4rm0n1c/goblindma/blob/main/evidence/2026-11-16-goblindma/findings.json) |
| `goblindma-reset-trial` | CONFIRMED | card-trial | After the card-to-host drain fix, 60 rounds of channel and engine resets under load accounted for all 7,560 descriptors with no faults on three images. | [goblindma: evidence/2026-11-16-goblindma/findings.json](https://github.com/h4rm0n1c/goblindma/blob/main/evidence/2026-11-16-goblindma/findings.json) |
| `goblindma-drain-defect` | CONFIRMED | card-trial-and-simulation | Before the fix, a drain that ignored an offered DDR read caused a channel DDR watchdog fault during reset trials; engine bench phase 8i reproduces it. | [goblindma: evidence/2026-11-16-goblindma/findings.json](https://github.com/h4rm0n1c/goblindma/blob/main/evidence/2026-11-16-goblindma/findings.json) |
| `goblindma-ecc-over-pcie` | CONFIRMED | card-trial | DDR ECC controller registers read through GoblinDMA BAR2 match the JTAG reading of 2026-10-13. | [goblindma: evidence/2026-11-16-goblindma/findings.json](https://github.com/h4rm0n1c/goblindma/blob/main/evidence/2026-11-16-goblindma/findings.json) |
| `qsfp-data-lane-pins` | CONFIRMED | card-trial-and-constraints | QSFP0 uses RX V2/T2/P2/M2 and TX U4/R4/N4/L4; QSFP1 uses RX K2/H2/F2/D2 and TX J4/G4/E4/C4; all eight lanes ran raw at 10.3125 Gb/s. | [evidence/2026-11-17-hardware/findings.json](evidence/2026-11-17-hardware/findings.json); [docs/PIN_MAP.md](docs/PIN_MAP.md) |
| `abi07-single-msi` | CONFIRMED | saved-card-and-host-record | A single event reached the host through MSI on the recorded ABI 0.7 image; earlier bind and BAR failures remain recorded. | [evidence/2026-11-17-review/findings.json](evidence/2026-11-17-review/findings.json) |
| `tmp411-limits` | CONFIRMED | saved-card-register-captures | Two TMP411A captures agree on 85 C high/THERM setpoints and 10 C hysteresis; board alarm routing and safe limits remain unknown. | [evidence/2026-11-17-review/findings.json](evidence/2026-11-17-review/findings.json) |
| `goblindma-duplex-alternation` | CONFIRMED | source-and-saved-card-logs | GoblinDMA v1.5 alternates DDR direction after every 64-byte line when both channels are busy; on the card, duplex reaches only 1.0-1.1 GB/s each way with 1 MiB descriptors. | [goblindma: evidence/2026-11-18-goblindma-plan/findings.json](https://github.com/h4rm0n1c/goblindma/blob/main/evidence/2026-11-18-goblindma-plan/findings.json) |

## Simulation-demonstrated

Host simulation only. Not a card measurement.

| Claim | Label | Context | Statement | Sources |
| --- | --- | --- | --- | --- |
| `ecc-model` | CONFIRMED | simulation | Vendor ECC passes 21032 cases in each simulator; raw injection controls are sticky and global. | [docs/DDR_ECC_FAULT_QUALIFICATION.md](docs/DDR_ECC_FAULT_QUALIFICATION.md) |
| `ddr-application-recovery` | CONFIRMED | paired-icarus-verilator-simulation-only | A finite application example waits for application acknowledgement and committed page retirement before allocating a replacement, verifies three full-page passes, and preserves another client's data. It stops on exhaustion or silent corruption. This does not qualify card integration or physical ECC injection. | [evidence/ddr-application-recovery/findings.json](evidence/ddr-application-recovery/findings.json) |
| `dma-completion-gate-contract` | CONFIRMED | paired-simulation-only | The DMA gate reports DONE only after matching HIP success, DDR idle and no DDR error. A timeout after acceptance reports UNCERTAIN. No card DMA run has exercised it. | [evidence/2026-11-11-knowledge/findings.json](evidence/2026-11-11-knowledge/findings.json) |
| `memory-application-recovery` | CONFIRMED | paired-simulation | A disposable-data application consumes fatal status and waits for both loss acknowledgement and committed retirement before replacing a page. | [evidence/2026-11-17-review/findings.json](evidence/2026-11-17-review/findings.json) |

## Build-verified

Compile, fit or timing result. Not a card measurement.

| Claim | Label | Context | Statement | Sources |
| --- | --- | --- | --- | --- |
| `boot-reader-model` | CONFIRMED | compile-and-simulation | Exact-part zero-I/O boot reader fits; functional netlist passes 295 model reads; live boot read is absent. | [docs/BOOT_STATUS_READER.md](docs/BOOT_STATUS_READER.md) |
| `crc-primitive` | CONFIRMED | compile | Exact-part configuration-CRC primitive fits with zero user I/O; integrated monitoring remains open. | [docs/CONFIGURATION_CRC_MONITOR.md](docs/CONFIGURATION_CRC_MONITOR.md) |
| `combined-fit-rejected` | CONFIRMED | compile | Completed physical-options candidate fails hot setup at -0.356ns and was rejected before loading. | [docs/checkpoints/2026-10-19-physical-options-rejected.json](docs/checkpoints/2026-10-19-physical-options-rejected.json); [docs/ENGINEERING_2026-10-19_COMBINED_PROFILE.md](docs/ENGINEERING_2026-10-19_COMBINED_PROFILE.md) |
| `combined-admission` | CONFIRMED | compile-rejected-historical | Admission-register candidate completed all stages but failed hot setup at -0.331ns; it was rejected before loading. Its successor is covered by later claims. | [docs/checkpoints/2026-10-19-reset-admission-rejected.json](docs/checkpoints/2026-10-19-reset-admission-rejected.json) |
| `combined-timing-closed` | CONFIRMED | compile | Exact combined candidate passes positive four-corner timing and reviewed pins/clocks/crossing bounds; minimum setup +0.043ns and hold +0.005ns. Existing coverage limits remain. | [evidence/combined-2026-10-19/physical-report-review.json](evidence/combined-2026-10-19/physical-report-review.json); [docs/checkpoints/2026-10-19-registered-ready-fit.json](docs/checkpoints/2026-10-19-registered-ready-fit.json) |
| `intel-avmm-dma-gen3-timing` | CONFIRMED | build-reports | Gen3 builds failed timing inside Intel's AVMM DMA at 250 MHz; the GoblinDMA image met timing with setup +0.275 ns. | [goblindma: evidence/2026-11-16-goblindma/findings.json](https://github.com/h4rm0n1c/goblindma/blob/main/evidence/2026-11-16-goblindma/findings.json) |
| `platform-footprint-0CzORQ` | CONFIRMED | fit-report | The GoblinDMA platform image 0CzORQ uses 19,566 of 172,600 ALMs, 326 of 2,014 RAM blocks and no DSP blocks. | [goblindma: evidence/2026-11-16-goblindma/findings.json](https://github.com/h4rm0n1c/goblindma/blob/main/evidence/2026-11-16-goblindma/findings.json) |
| `ddr-operating-point` | CONFIRMED | timing-reports | Our images run DDR3-1600 with a 200-MHz AFI clock and 12.8 GB/s peak, the installed devices' maximum. | [evidence/2026-11-17-hardware/findings.json](evidence/2026-11-17-hardware/findings.json) |

## Offline analysis

Analysis of saved data, models or source. Not a new card measurement.

| Claim | Label | Context | Statement | Sources |
| --- | --- | --- | --- | --- |
| `reset-domain-source-scope` | CONFIRMED | current-source-as-found-not-old-SOF-provenance | Selected HIP reset combines PERST and boot delay; Qsys host control resets from HIP status. DDR external reset is tied deasserted; optional acquisition reset paths use board clock. This does not prove memory retention on a card reset. | [evidence/2026-10-27-reset-power/findings.json](evidence/2026-10-27-reset-power/findings.json) |
| `pcie-gen2x8-reconfig-driver-count` | CONFIRMED | source-generation-defect | A Gen2 x8 build needs eight PCIe reconfiguration-driver interfaces and ten transceiver-controller interfaces. Our generator had left the driver at one. Its effect on earlier unstable links is UNKNOWN. | [evidence/2026-11-11-knowledge/findings.json](evidence/2026-11-11-knowledge/findings.json) |
| `pcie-gen3-factory-eq-table` | CONFIRMED | factory-image-decode | The only Gen3 hard IP difference from a default Quartus build is the phase-2 equalisation request table. Documented IP parameters reproduce it; table entries 17 to 24 must be set explicitly. | [evidence/2026-11-11-gen3/findings.json](evidence/2026-11-11-gen3/findings.json) |
| `quartus-synchronizer-ram-inference` | CONFIRMED | compilation | Quartus 25.1 inferred an 80-bit, three-stage synchronizer as shift-register RAM until preserve and AUTO_SHIFT_REGISTER_RECOGNITION OFF were set. | [evidence/2026-11-12-gen3-dma/findings.json](evidence/2026-11-12-gen3-dma/findings.json) |
| `gen3-250mhz-seed-sensitivity` | CONFIRMED | compilation | The Gen3 DMA image met 250-MHz timing with seed 5 by 0.003 ns and failed with seeds 1 and 4. | [evidence/2026-11-12-gen3-dma/findings.json](evidence/2026-11-12-gen3-dma/findings.json) |

## External source

Vendor, manufacturer or community source. Not our measurement.

| Claim | Label | Context | Statement | Sources |
| --- | --- | --- | --- | --- |
| `crc-67-bit-format` | CONFIRMED | vendor-source-and-offline-fit | StratixV CRC observation fits without user pins; vendor EMR format is67bits. Live integration and correction are not qualified. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `community-readme-audit` | CONFIRMED | public-source-inspection | All six linked repos and seed match preserved heads;165 source files,6 worksheets,20 issue/PR records and55 comments audited at stated scope. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `ocs-host-modes` | CONFIRMED | manufacturer-interface-specification | Microsoft OCSv2 distinguishes1x16/2x8/4x4 host modes; this does not prove Catapult endpoint implementation. | [evidence/2026-10-26-sweep/findings.json](evidence/2026-10-26-sweep/findings.json); [evidence/2026-10-26-sweep/sources.json](evidence/2026-10-26-sweep/sources.json) |
| `independent-pcie-source` | CONFIRMED | public-source-and-metadata | Independent racerxdl source corroborates known pins and configures one Gen1x1 HIP; no x16 implementation or physical acceptance record supplied. | [evidence/2026-10-26-sweep/findings.json](evidence/2026-10-26-sweep/findings.json); [evidence/2026-10-26-sweep/sources.json](evidence/2026-10-26-sweep/sources.json) |
| `community-driver-static-review` | CONFIRMED | static-public-source-analysis | Separate GPLv2 community driver has completion ordering, timeout, bounds, mapping and teardown defects; no runtime test or binding performed. | [evidence/2026-10-26-sweep/findings.json](evidence/2026-10-26-sweep/findings.json); [evidence/2026-10-26-sweep/sources.json](evidence/2026-10-26-sweep/sources.json) |
| `mle-erd105-lead` | CONFIRMED | vendor-publication | January2026 MLE changelog names Storey Peak ERD105; overview maturity labels conflict and licensed source access is described. | [evidence/2026-10-26-sweep/findings.json](evidence/2026-10-26-sweep/findings.json); [evidence/2026-10-26-sweep/sources.json](evidence/2026-10-26-sweep/sources.json) |
| `hpe-maintenance-cable` | CONFIRMED | manufacturer-parts-catalog | Official PartSurfer identifies838875-001 as maintenance USB/FPGA cable, separately from838874-001 pass-through module. | [evidence/2026-10-26-sweep/findings.json](evidence/2026-10-26-sweep/findings.json); [evidence/2026-10-26-sweep/sources.json](evidence/2026-10-26-sweep/sources.json) |
| `power-hotswap-controller-lead` | COMMUNITY-CONFIRMED | Storey-and-Pikes-BOM-identification-with-vendor-capability | Both community BOMs identify PU12 as ES1010SI. The vendor device supports an external-FET overcurrent latch with EN-controlled recovery; installed-card identity, branch and control routing remain unknown. | [evidence/2026-10-27-reset-power/findings.json](evidence/2026-10-27-reset-power/findings.json); [evidence/2026-10-27-reset-power/acquisitions.json](evidence/2026-10-27-reset-power/acquisitions.json) |
| `pcie-gen3x8-ip-boundary` | CONFIRMED | vendor-ip-inspection | In Quartus 25.1 the Avalon-MM hard IP component rejects Gen3 x8. Gen3 x8 needs the 256-bit component with eleven reconfiguration interfaces and adaptive equalisation. | [evidence/2026-11-11-knowledge/findings.json](evidence/2026-11-11-knowledge/findings.json) |
| `pcie-test-in-a8` | COMMUNITY-CONFIRMED | vendor-documentation | Intel documents hip_ctrl test_in as 0xA8. Bit 5 set keeps the LTSSM out of compliance mode. Our older images used 0x88. Its effect on this card is not isolated. | [evidence/2026-11-11-knowledge/findings.json](evidence/2026-11-11-knowledge/findings.json) |
| `pins-package-pad-functions` | CONFIRMED | vendor-package-table | Seven measured-low pads have optional configuration functions in the F1517 package table, including RZQ, CLKUSR and DEV_OE. Their board connections remain UNKNOWN. | [evidence/2026-11-11-knowledge/findings.json](evidence/2026-11-11-knowledge/findings.json) |
| `power-regulator-ids` | CONFIRMED | marking-and-vendor-docs | PU10, PU15 and PU16 are EN2342QI, PU8 is ER3105DI and PU13 is EY1602SI-ADJ; none has a management bus. | [evidence/2026-11-17-hardware/findings.json](evidence/2026-11-17-hardware/findings.json); [docs/POWER_COMPONENTS.md](docs/POWER_COMPONENTS.md) |

## Proposed, inferred or open

Not demonstrated. The statement gives the open question or the proposal.

| Claim | Label | Context | Statement | Sources |
| --- | --- | --- | --- | --- |
| `memory-physical-cause` | UNKNOWN | unresolved | A particular failing physical device or manufacturing cause is not established. | [docs/DDR_RELIABILITY.md](docs/DDR_RELIABILITY.md); [docs/CONFIGURATION_AND_DDR.md](docs/CONFIGURATION_AND_DDR.md) |
| `runtime-retirement` | UNVERIFIED | hardware-acceptance-open | Runtime fault and ownership logic has simulation coverage; controlled physical DBE retirement is not qualified. | [docs/DDR_RELIABILITY.md](docs/DDR_RELIABILITY.md); [docs/DDR_ECC_FAULT_QUALIFICATION.md](docs/DDR_ECC_FAULT_QUALIFICATION.md); [LIMITATIONS.md](LIMITATIONS.md) |
| `packet-drop-cause` | UNVERIFIED | unresolved | The between-session lane7 RX-drop mechanism is not established. | [docs/checkpoints/2026-10-19-packet-lifecycle-dac.json](docs/checkpoints/2026-10-19-packet-lifecycle-dac.json) |
| `u74-marking` | INFERRED | vendor-marking-match | User-observed P617A matches PCA9617ADP; complete physical bus route remains unknown. | [docs/U74_MANAGEMENT_INVESTIGATION.md](docs/U74_MANAGEMENT_INVESTIGATION.md) |
| `settings-region` | UNKNOWN | unresolved | No application-owned nonvolatile settings region is established. | BOOT_IDENTITY_AND_RECOVERY_POLICY_RE.md (not published); QSFP_CONTROLS_AND_BOOT_OWNERSHIP_RE.md (not published) |
| `host-freeze-cause` | UNKNOWN | unresolved | No single hardware or software cause of the earlier complete host freeze is proved. | [docs/APPLICATION_PLATFORM.md](docs/APPLICATION_PLATFORM.md); [LIMITATIONS.md](LIMITATIONS.md) |
| `combined-concurrent` | UNVERIFIED | acceptance-open | Simultaneous packet/DMA workload is not qualified; existing host workflow requires packet TX/session stopped. | [scripts/run-pcie-ddr-workflow.py](scripts/run-pcie-ddr-workflow.py); [LIMITATIONS.md](LIMITATIONS.md) |
| `total-card-power` | UNKNOWN | coverage-open | The monitored rail has not been established as total-card input. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `remote-diode-location` | UNKNOWN | physical-routing-and-calibration-open | Clear OPEN samples do not establish physical sensing location, absolute accuracy or complete fault coverage. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `clock-preset-frequency` | INFERRED | saved-registers-and-family-map | Four equal presets decode as nominal644.53125MHz assuming the documented crystal; absolute frequency and enables remain unqualified. | [evidence/2026-10-26/findings.json](evidence/2026-10-26/findings.json) |
| `mle-physical-bringup` | UNVERIFIED | commercial-source-lead | No public ERD105 board-support package or Storey-specific physical test record acquired in this bounded sweep. | [evidence/2026-10-26-sweep/findings.json](evidence/2026-10-26-sweep/findings.json); [evidence/2026-10-26-sweep/sources.json](evidence/2026-10-26-sweep/sources.json) |
| `catapult-true-x16` | UNVERIFIED | implementation-and-card-evidence-gap | Host interface x16 option is documented, but no examined Catapult implementation or single-endpoint negotiatedx16 record establishes support. | [evidence/2026-10-26-sweep/findings.json](evidence/2026-10-26-sweep/findings.json); [evidence/2026-10-26-sweep/sources.json](evidence/2026-10-26-sweep/sources.json) |
| `academic-sdk-acquisition` | UNVERIFIED | bounded-public-index-inspection | Public institutional metadata did not yield the missing SDK ZIP or release hash; encrypted tutorial and failed archive request remain limitations. | [evidence/2026-10-26-sweep/findings.json](evidence/2026-10-26-sweep/findings.json); [evidence/2026-10-26-sweep/sources.json](evidence/2026-10-26-sweep/sources.json) |
| `pu17-marking-ambiguous` | UNKNOWN | community70H-mark-versus-incompatible-primary-manufacturer-tables | RP101N251B LDO and XC6111 reset/watchdog-family marking rules can produce70H. No own-card PU17 identity, selected candidate or active external watchdog requirement is established. | [evidence/2026-10-27-reset-power/marking-evidence.json](evidence/2026-10-27-reset-power/marking-evidence.json); [evidence/2026-10-27-reset-power/findings.json](evidence/2026-10-27-reset-power/findings.json) |
| `u65-related-powerstage-lead` | INFERRED | related-board-BOM-type-with-conflicting-marking-provenance | Pikes BOM row19 calls U65 a dual N-channel MOSFET, with inconsistent manufacturer/part notes. This is a power-stage lead; our reported DG04AP0500 identity and connections remain unknown. | [evidence/2026-10-27-reset-power/findings.json](evidence/2026-10-27-reset-power/findings.json); [evidence/2026-10-27-reset-power/sources.json](evidence/2026-10-27-reset-power/sources.json) |
| `pcie-x202-riser-only` | INFERRED | card-measurement | Our images on the X202_Y12 hard IP (AV2 group) trained Gen1 x8 in the full slot in October 2026, then stopped linking there by November, when the slot was found set to x8x8 bifurcation; they still linked on the lane-0 riser. | [evidence/2026-11-10-pcie/findings.json](evidence/2026-11-10-pcie/findings.json), [docs/DIRECT_SLOT_FPGA_MANAGEMENT.md](docs/DIRECT_SLOT_FPGA_MANAGEMENT.md) |
| `pcie-x0-fix-cause-split` | UNKNOWN | not-isolated | It is not known whether the hard IP move or the six factory transceiver settings is the necessary change. Both were applied together. | [evidence/2026-11-10-pcie/findings.json](evidence/2026-11-10-pcie/findings.json) |
| `pcie-bifurcation-x8x8` | UNVERIFIED | not-tested | x8/x8 bifurcation is untested. With the BIOS set to x8x8, the second root function did not appear on our host. | [evidence/2026-11-10-pcie/findings.json](evidence/2026-11-10-pcie/findings.json); [evidence/2026-11-11-gen3/findings.json](evidence/2026-11-11-gen3/findings.json) |
| `pcie-gen3-eq-table-necessity` | UNKNOWN | not-isolated | Our Gen3 probe used the factory equalisation table. Whether Intel default presets also train on this host is not tested. | [evidence/2026-11-11-gen3/findings.json](evidence/2026-11-11-gen3/findings.json) |
| `ddr-third-bad-page` | UNKNOWN | not-isolated | The Gen3 run reported three bad DDR pages where Gen2 runs reported two; the cause is not isolated. | [evidence/2026-11-12-gen3-platform/findings.json](evidence/2026-11-12-gen3-platform/findings.json) |
| `goblindma-duplex-cause` | INFERRED | card-counters-and-design | The duplex slowdown comes from DRAM read/write turnaround, because the line arbiter alternates direction on every DDR line. | [goblindma: evidence/2026-11-16-goblindma/findings.json](https://github.com/h4rm0n1c/goblindma/blob/main/evidence/2026-11-16-goblindma/findings.json) |
| `memory-round` | INFERRED | system-design-model | A 1024-cycle round is proposed for shared DDR service; its physical guarantee is unverified. | [evidence/2026-11-17-memory/findings.json](evidence/2026-11-17-memory/findings.json) |
| `v15-duplex-common-interval` | CONFIRMED | saved-card-log-review | Four duplex descriptor/placement medians have common-interval aggregates 1483.5, 1480.3, 2078.8 and 1661.9 MB/s; separate directional rates must not be added. | [evidence/2026-11-17-memory/findings.json](evidence/2026-11-17-memory/findings.json) |
| `v2-predictions-not-card` | INFERRED | cycle-model-with-retained-discrepancy | Revision-2 duplex throughput is a model prediction; same-bank 1 MiB card comparison remained 18–23 percent optimistic. | [evidence/2026-11-17-memory/findings.json](evidence/2026-11-17-memory/findings.json) |
| `shared-ddr-default-fault-boundary` | INFERRED | system-design-proposal | The later proposal fetches descriptors ahead but issues and retires in order to retain the v1.5 fault boundary. | [evidence/2026-11-17-memory/findings.json](evidence/2026-11-17-memory/findings.json) |
| `goblindma-plan-v15-25` | CONFIRMED | design-decision | GoblinDMA v2 is superseded with no RTL written; the plan is to finish v1.5 and then add 2.5 direction batching and a shared DDR scheduler. | [goblindma: evidence/2026-11-18-goblindma-plan/findings.json](https://github.com/h4rm0n1c/goblindma/blob/main/evidence/2026-11-18-goblindma-plan/findings.json) |
