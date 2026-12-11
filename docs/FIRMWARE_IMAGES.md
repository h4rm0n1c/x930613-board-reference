# Firmware images and recovery reference

Verified from saved files: 2026-10-25. Board: Microsoft X930613-001, Storey Peak.

**CONFIRMED — saved evidence:** These 14 images have retained card-trial records.
Their current SOF hashes match the recorded identities. No new card trial occurred.
All profiles have bounded laboratory evidence. None establishes whole-card acceptance.

Use the machine-readable catalog (internal record, not published) for full paths, hashes,
matching tools, source records and trial results. The IDs below are local catalog labels.

## Select an application image

All five images expose PCIe `1172:0001` and a CATP control header.
All have a 32 KiB BAR2. BAR0 sizes differ.

| ID | Use | ABI; BAR0 | Measured operation | Limit |
| --- | --- | --- | --- | --- |
| R07 | Recovery and control baseline | 0.7; 4 KiB | DDR qualification, page exclusion, allocation and health events; MSI; Gen1 x8 in full slot | Link-width stability remains open. No active QSFP or integrated external telemetry. |
| D128 | DDR payload integrity | 0.8; 4 KiB | Gen2 x1; eight-page isolation; 128 full-page iterations; 846 completed DMA chunks | Frozen native128 DMA profile. QSFP held in reset. Additional timing-margin goal missed. |
| N80 | Raw QSFP PRBS and die temperature | 0.10; 16 KiB | Eight 10.3125 Gbit/s paths; 30 seconds; 2.475 trillion bits without errors or lost locks | Raw serial evidence. No Ethernet qualification or module-control service. BME off. |
| P11 | Packet lifecycle diagnosis | 0.11; 16 KiB | 33 strict batches pass; all 34 active intervals pass, totaling 4,352 frames | **Known fault:** retained lane-7 RX drop makes strict batch 34 fail. BME off. |
| C11 | Combined DDR, packet and die-temperature trial | 0.11; 16 KiB | Eight clean packet batches, 1,024 frames, alternating with DDR tests | Workloads were sequential. Setup margin 0.043 ns; hold margin 0.005 ns. Timing coverage incomplete. |

**INFERRED — selection guidance:** Prefer R07 for rollback and C11 for a repeat
of the retained combined experiment. Review each runtime state before loading.
P11 is a fault-investigation image, with a recorded strict failure.

ABI version and image ID do not identify a unique SOF.
P11 and C11 have the same ABI but different capabilities and hashes.
The R07 checkpoint also contains a different `candidate.sof` without the same DDR service.
Use the exact `baseline-abi07.sof` file for R07.

## Match the host tool

Paths in this table are relative to each image's artifact directory, unless stated otherwise.
The catalog records each tool's absolute path and current SHA-256.
Frozen trial runners describe historical preconditions. Review them before reuse.
Old x1, unbound-driver or power-policy assumptions can differ from the current host state.

| ID | Matching tools | Required profile |
| --- | --- | --- |
| R07 | Repository `scripts/read-platform-pcie.py`; retained `catapult_control.ko` identified in the catalog | Exact ABI07 control/event image. Physical MSI evidence applies to the retained module binary. |
| D128 | `pcie-ddr-roundtrip`; `run-reviewed-volatile.py` | Explicit 16-byte native beats; bit-11 quadword mode; 127 beats, 2,032 bytes per command; first 1 MiB IOVA. |
| N80 | `host-source/scripts/native-qsfp.py`; `native-qsfp-mmio32.so`; `evaluate-dac-case.py` | NAT1 at BAR0+0x1000; 80 parallel bits per lane; TMP1 at +0x2000. |
| P11 | `host-source/scripts/packet-qsfp.py`; `packet-mmio.so`; `packet-operation.py` | PKT1 packet-v1 at BAR0+0x1000; TMP1 at +0x2000. Preserve retained faults. |
| C11 | `host-fix/scripts/read-platform-pcie.py`; `host-source/scripts/packet-qsfp.py`; `packet-mmio.so`; `ddr-roundtrip128` | PCIe interface 0.2, DMA1, native 16-byte beats, 2,032-byte commands, first 1 MiB IOVA; PKT1 and TMP1. |

The older C11 `host-source` control reader rejects its 16 KiB BAR0.
Use the recorded `host-fix` reader.
The catalog also identifies maintained source tools. Their current hashes do not prove historical binary equivalence.

BAR2 contains the HIP control region, interrupt status at +0x40, interrupt mask at +0x50,
and DMA registers at +0x4000.
Use [the DMA profile](DMA_TRANSPORT_PROFILE.md) for field definitions and discovery limits.
CPU BAR access does not expose DDR payload bytes.
The bounded native128 tests use owned DDR pages through the internal 0x200000 aperture.
Stop packet operation before C11 VFIO DMA. Keep ownership exclusive.

## Select a finite diagnostic image

These nine images replace the application image during observation.
They provide no PCIe endpoint, CATP ABI or host BAR.
Each recorded trial returns to R07.
Report identifiers below belong to the matching image and decoder.

| ID | Purpose and report | Measured scope | Limit |
| --- | --- | --- | --- |
| BRD1 | External telemetry; BRT0+BRT1, 288 bits each; local BRD1/1 register image | One finite temperature and voltage/current batch | No shared PCIe service. Monitor-bus ownership and at24 coordination required. Remote accuracy and total-card power coverage unknown. |
| QSID | NIC DAC identity; QSID, 288 bits, eight pages | 103 guarded reads; module identity and both checksums | NIC bus only. No module-control, page-selection or EEPROM data write. |
| QSRD | Management presence and cage mapping; QSRD, 96 bits | NIC=QSFP0 AB24/AC24; Switch=QSFP1 AA25/AB25 | Current-address bytes do not establish full identity or physical serial-lane mapping. |
| I2CR | Known-address discovery; I2CR, 488 bits | 28 fixed current-address reads across four bus pairs | No blind scan. Bus bias and shared ownership must be established. |
| U5 | Corrected finite monitor reader; U5RD, 288 bits | Eight successful pointer reads with corrected final NACK | Use the `u5-nack` image. The older `u5` image fails final-NACK qualification. |
| CLK24 | Clock registers 0–23; CLK0/1/2, 288 bits each | One snapshot; four equal presets | Compressed SOF. No frequency or enable change. Register-derived frequency is inferred. |
| CLK1 | Historical clock timing probe; CLRD, 128 bits | Register-0 reads at nominal 100, 10 and 1 kHz | Prefer CLK24 for the complete snapshot. Compressed SOF. |
| PAD | Passive pad samples; native 2,775-bit SAMPLE/PRELOAD | 565 input pads and known LED heartbeat | Requires its own post-configuration BSDL. No EXTEST, voltage or output-safety conclusion. |
| ACT | Passive activity; PASC, 160 bits, 134 pages | Finite 1 ms and 1 s observations; 19 detailed channels | First 32 events retained. Overflow truncates events; counters continue. Unknown pad identities remain unknown. |

Use each catalog entry's Tcl reader and decoder together.
BRD1's original archive omitted two readout Tcl files.
Exact copies were recovered from the build cache and checked against the original review hashes.
The supplemental archive (internal record, not published)
records their origin. The original archive remains unchanged.
Stage those copies with the original BRD1 files before reviewing a repeat trial.

CLK24 and CLK1 are stored as `.sof.gz` files.
Extract each into a fresh ignored build directory before any separately reviewed load.
Check the extracted SOF hash below. The catalog records the compressed-container hash separately.

## Recovery requirements

These are review requirements for a bounded volatile recovery.
They do not form an unconditional loader procedure.
Use the retained latest restore record (not published: private build output, regenerable working data)
and its cataloged `run-trial.py` as evidence.
Use the [driver recovery record](ENGINEERING_2026-10-23_KERNEL_DRIVER_BIND.md) for BAR and MSI failure handling.

1. Record endpoint ownership, DMA state, root-port policy and host coexistence.
2. Establish that DMA cleanup is certain before removing ownership or changing the image.
3. Stop if a post-GO failure leaves DMA completion uncertain.
4. Retain mappings and keep the root awake while resolving uncertain DMA ownership.
5. Review driver removal and confirm BME is off before endpoint removal.
6. Verify the current topology before isolating the FPGA root port.
7. Check FPGA IDCODE `029070DD` and the full R07 SOF hash.
8. Use a separately reviewed volatile SRAM load.
9. Restore the saved root Link Control value before a scoped rescan.
10. Reconcile endpoint BAR values with Linux assignments before MMIO.
11. Wait for fresh DDR READY and validate the new allocator generation.
12. Preserve startup events before restoring the required driver mode.
13. Confirm DMA idle before enabling bus mastering for MSI operation.
14. Verify final ownership, root policy, RAID access and at24 ownership.

On the recorded host, FPGA `0000:02:00.0` is below root `0000:00:03.0`.
Adaptec `0000:01:00.0` is a separate controller. Recheck topology before any future action.
Do not copy a root-port Link Control constant from an old trial.

A volatile reload can zero endpoint BAR registers while Linux retains assignments.
The BAR recovery helper (internal record, not published) handles only the guarded
R07-style 4 KiB BAR0 and 32 KiB BAR2 reset-to-zero case.
It requires an unbound endpoint, BME off and a single downstream function.
Other mismatches require investigation.

DDR bad-page counts can change across qualifications. Check capacity accounting and generation, not a fixed bad-page count.
Polling-only and MSI-bound restoration are distinct targets.
The latest retained restore reached READY, Gen1 x8, and MSI binding.
It reported three bad pages and 1,048,573 usable pages; no DMA request occurred.
Health-event MSI evidence does not establish DMA-completion delivery.
Preserve sticky AER status as evidence. Do not clear faults to make recovery appear successful.

## Provenance and exclusions

**UNKNOWN:** R07's original source-to-SOF build binding.
Other entries retain build/input records; none is assigned a Git revision by this catalog.
Saved files and hashes establish artifact identity, not reproducible-build acceptance.

This list selects measured images with useful retained operating evidence.
It excludes synthetic RE controls, NEVER LOAD images, rejected candidates and obsolete transport profiles.
Factory flash captures are evidence, not the qualified volatile recovery image.
A modern source build does not inherit an old image's physical acceptance.

Saved FRU, module and monitor captures can be decoded without loading an image.
Use [the FRU reference](CARD_FRU_IDENTITY.md), [module identity](PERIPHERAL_IDENTITY_CHECKS.md)
and their saved evidence for those tasks.

## Offline verification

The saved verification report (internal record, not published)
records PASS for 14 SOFs, two gzip payloads, 111 file references,
123 original diagnostic-review inputs and three saved CATP headers.
All relative links in this reference resolve.
No Quartus compilation, simulation, full `make check` or hardware check was run.
This change consolidates documentation and saved-file identities.

## Exact image identities

Prefixes: `C` = `<archive>`;
`D` = `<corpus>/docs/`.
Hashes identify SOF bytes after decompression where applicable.

- **R07** — `C/20261017-pcie-actual-gen2-x8/baseline-abi07.sof`

  SHA-256: `8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477`

- **D128** — `C/20261018-gen2-native128/candidate.sof`

  SHA-256: `e394a83f2beeed6e6b5a6b514fa99ea86b8f5b0d39b7912370f89df8327c871e`

- **N80** — `C/20261018-native80-soak-expiry/candidate.sof`

  SHA-256: `115c2112540cd95ad44e4ad9ad059d22027af2b30768941686c9637cac9d81bc`

- **P11** — `C/20261019-packet-lifecycle-dac/candidate.sof`

  SHA-256: `3a6802a0a2278b2a31d1c0a5aed851fbd89cd44316673118d760eaa415996834`

- **C11** — `C/20261019-combined-ready-hardware/candidate.sof`

  SHA-256: `4b42e9d9224a922fe0d448648a0ddc92c41387a2af3406db75e26d10ca0c96e5`

- **BRD1** — `D/board-telemetry-service-20261022/reviewed-project/observer.sof`

  SHA-256: `24bde5c7304d2f7137ccea727539aaa8da58d05d2e946430668dbcd2de6a3ba8`

- **QSID** — `D/peripheral-identity-20261025/records/qsfp-build/observer.sof`

  SHA-256: `858c6ecad23bb4d22ae08a6dc8607414fcc54878e481dea9abfcd8dccee14026`

- **QSRD** — `D/qsfp-current-read-20261021/observer/observer.sof`

  SHA-256: `be1c693cadab34575bbc2a0642236ede4cb3a0c8efc1708d58162f6eadf7ab15`

- **I2CR** — `D/known-i2c-addresses-20261022/observer.sof`

  SHA-256: `c1229318b455abc386efb71ff04b8e7485ca0d5bbed97c62a317ded557fdf19c`

- **U5** — `D/direct-slot-fpga-management-20261022/u5-nack/observer.sof`

  SHA-256: `c74523393a341f8ce59388a4e6728d302a6f20d84865cf463cf6acce9634a5a7`

- **CLK24** — `D/clock-snapshot-20261021/reviewed-project/observer.sof.gz`

  SHA-256: `5f44e49dddc63624e08bb2c3f8687d69b953f05cd364f58bd6d60da651ea39fe`

- **CLK1** — `D/clock-peripheral-20261021/reviewed-project/observer.sof.gz`

  SHA-256: `c11bff4a69f6f8b779fb873cf2c75be850564b761eaee3adf5e2dbfdc1f76a2b`

- **PAD** — `D/passive-observation-20261020/observer/observer.sof`

  SHA-256: `320794144034260ac8f849ce51bf5f32b7633cdea30d6d02e1188c921a85adb8`

- **ACT** — `D/passive-activity-20261021/observer/observer.sof`

  SHA-256: `a2f7f1d1a4f76a8d37b2bd164fde2ca6d323b645d8a0c410685a25634dbd06fa`

