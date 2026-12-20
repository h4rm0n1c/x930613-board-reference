# Publication record and corrections

This record replaces the dated update notes kept in the private reference repository
(`evidence/PUBLICATION.md`, through 2026-11-24). Those notes are not part of this release.

## Corrections to the November 2026 records

1. **2026-11-18 source snapshot: Intel files were included, contrary to its README.**
   - The private snapshot `snapshots/2026-11-18-source/hardware/pcie_gen3_probe/` contained two Intel-derived files:
     - `example.sdc`, which carries an Altera licence header that does not grant redistribution;
     - `pcie_de_ep_dma_g3x8.qsys`, Intel's PCIe AVMM DMA example system as re-saved by Qsys.
   - Its README said no Intel generated files were included. That statement was wrong.
   - Neither file is in this release. Recreate both from `ip/altera/altera_pcie/altera_pcie_hip_256_avmm/example_design/sv/` in your own Quartus 25.1 installation.
2. **Development repository third-party policy.** The development repository's `third_party/README.md` said "Nothing is vendored here", but `hardware/pcie_gen3_probe/example.sdc` (Intel) was tracked. It is not in this release.
3. **Card and cable identifiers.** The card serial was redacted in November, but one QSFP DAC cable serial was not. It is redacted here.

## How this release was prepared

- **Sources:** pinned revisions only.
  - The development repository is at local checkpoint `96876c8`, its full working tree as of 2026-12-11.
  - The private reference repository is at `4af2004`.
  - No Git history is carried into this repository.
- **Selection:** an explicit allowlist and exclusion list.
- **Transforms (2026-12-11):**
  - Local path prefixes became `<dev>`, `<corpus>`, `<reference>` and `<archive>`.
  - Serials and LAN addresses were redacted.
  - Patch references were neutralised.
- **Reduction (2026-12-12):** material in these categories was removed, and each removal is logged:
  - facts decoded from the factory configuration image;
  - material derived from Microsoft software;
  - results that depend on a modified Quartus fitter;
  - Quartus and Intel IP benchmarking, characterisation and comparison results;
  - references that depend on unpublished repositories.
- **Screening:** each file was checked for vendor licence headers, generator banners, Qsys system XML, decompiler output, credentials, serials, binary formats and patch references.
- **Release checks:** [VALIDATION.md](VALIDATION.md) lists the checks that ran on this tree. No hardware was accessed.
- **Publication changes (2026-12-12):**
  - Throughput, latency and stall figures measured with the withheld PCIe settings were replaced by "(card figure omitted)"; one claim made only of such figures was removed.
  - The first card result with the default settings was added ([record](evidence/2026-12-12-default-settings/findings.json)). That run accessed hardware; the release checks above did not.
  - Two build options that need unpublished files now stop with an error: `PLATFORM_DDR_DMA_TARGET` and `PLATFORM_PCIE_LINK_PROBE`.
- **Release 0.2.0 (2026-12-14), owner decision to publish more:**
  - The six PCIe transceiver settings and the Gen3 equalisation table decoded from the factory image were restored, with the method in [PROVENANCE.md](PROVENANCE.md). Other factory-image decodes stay out.
  - `scripts/pcie-hip-x0.py` appends the settings again by default; `CATAPULT_PCIE_XCVR=quartus` keeps the Quartus defaults.
  - Card throughput, latency and stall figures and the removed claim were restored.
  - Timing, placement and resource results of our own Quartus builds, including results inside Intel IP, were restored.
  - Material derived from Microsoft software, results that depend on a modified Quartus fitter, and the partial reconfiguration and fabric research stay out.
- **Card result (2026-12-14), owner-requested:** one volatile load of the 0.2.0 default build (card settings, SOF `33d82e32…`) trained Gen2 x8 and held 60 s ([record](evidence/2026-12-14-card-settings/findings.json)). That run accessed hardware.
- Recorded results keep their original evidence labels.
- **Release 0.3.0 (candidate, 2026-12-20), owner decision to publish more engineering records:**
  - 25 dated engineering records from the development repository (checkpoint `96876c8`) were added to `docs/`, with the 8 machine-readable checkpoints they cite. They cover DDR round trip, isolation and sustained tests, QSFP CSR and DAC cold boot, PCIe link readback and the Gen2 reference review, the 2026-11-04 Gen2 x8 trial, the 2026-11-05 minimal-endpoint record (the X0 finding), dual-HIP and bifurcation notes, board markings, telemetry, SMBus and I2C discovery, passive pad observation, the PCIe clock buffer, reset and power ownership, the Ethernet packet path and the U5 monitor.
  - Each was filtered by a recorded rule set: local paths became `<dev>`, `<corpus>`, `<archive>` and `<quartus-install>`; links to unpublished pages are marked "(not published)".
  - Removed from them: the Microsoft-metadata section of the dual-HIP record, one reset row derived from Microsoft software, and two references to other factory-image decodes. The 2026-11-05 record keeps its factory-image comparison, whose six settings chapter 05 already publishes.
  - `CHECK_REPORT.tsv`, a staging scan output committed by mistake in `eaeac3a`, was removed; it made `make docs-check` fail.
  - `hardware/platform/rtl/async_fifo.sv` declares `rptr_gray` before its first use, so strict SystemVerilog tools such as Questa compile it. Behaviour is unchanged.
  - The partial reconfiguration shell is now published separately as [x930613-pr-shell](https://github.com/h4rm0n1c/x930613-pr-shell), for simulation. LIMITATIONS.md lists the one further factory-image fact that the 2026-11-05 record carries.
