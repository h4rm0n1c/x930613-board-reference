# External sources

Keep external software and documents outside the implementation tree.
Record the URL, revision or hash, purpose, local path, and modifications.
Keep upstream license notices.
A source URL is not evidence that its current contents match a preserved revision.

| Source | Preserved revision or role |
| --- | --- |
| [pp-sp-reference-design](https://github.com/j-marjanovic/pp-sp-reference-design) | `15e382ec0663fa666e09633eec353ffcc7b49dcf`; board constraints and legacy IP |
| [PCIe lane-name correction](https://github.com/j-marjanovic/pp-sp-reference-design/commit/e29f06a453d3b7f9638e1034524396cdbaeda98d) | Historical naming correction; compare pins |
| [storey-peak](https://github.com/ruurdk/storey-peak) | `93b77fbe34628c8b00d33e6b389619512732fa04`; board collection |
| [otma-pin-re](https://github.com/j-marjanovic/otma-pin-re) | `a2c9cf0b8010f2c9ace1dd4c1c73e8e1b70a7e89`; pin recovery |
| [Pikes Peak collection](https://github.com/wirebond/catapult_v2_pikes_peak) | `0efd9c53f54791a837aa0937812b7de499ca676b`; related board evidence |
| [DDR3L pinout](https://github.com/MorriganR/Microsoft-Catapult-DDR3L-pinout) | `a7048550b60390934738f3046b84fbb842a55f20`; independent recovery |
| [JTAG MPSSE cable](https://github.com/tow3rs/jtag-mpsse-blaster) | `c4ac7853081298bf37a51bc2b623c044a041a9ad`; working cable source |
| [verilog-ethernet](https://github.com/alexforencich/verilog-ethernet) | `77320a9471d19c7dd383914bc049e02d9f4f1ffb`; external MAC dependency |
| [PCA9617A datasheet](https://www.nxp.com/docs/en/data-sheet/PCA9617A.pdf) | Vendor evidence for U74 marking and enable behavior |
| [ASD-STE100 Issue 9](https://www.asd-ste100.org/assets/files/ASD-STE100_ISSUE9.pdf) | Writing reference, dated 2025-01-15; not redistributed |

The October 26 source audit checks all six GitHub repositories linked from the v3 README, plus the seed.
All seven preserved revisions matched upstream HEAD at that audit.
The [revision register](../evidence/2026-10-26/community-sources.json) records exact identities.
It does not claim every binary artifact or recursively linked project was examined.

| Additional source | Revision or evidence |
| --- | --- |
| [v3 resource index](https://github.com/tow3rs/catapult-v3-smartnic-re) | `dc125eab3ea1d2c3e4fa62543868977a0142e019`; Arria 10 mappings are not v2 assignments |
| [OCS adapter](https://github.com/j-marjanovic/ocs-tray-mezzanine-adapter) | `615f8ecc46d45509489b2cb63000085243fa8d46`; adapter schematic and revA corrections |
| [Alternative JTAG bridge](https://github.com/j-marjanovic/jtag-quartus-ft232h) | `b32ebb43c99876d626993135eecd892d43d1b93f`; initialization and loader diagnostics |
| [Shared v2 pinout](https://github.com/j-marjanovic/pp-sp-reference-design/issues/7#issuecomment-2378456014) | Author confirmation; COMMUNITY-CONFIRMED |
| [JTAG console correction](https://github.com/tow3rs/jtag-mpsse-blaster/issues/2) | Version 1.0.2 naming fix; reported on X930613-001 |
| [TMP411](https://www.ti.com/lit/ds/symlink/tmp411.pdf) | Coherent temperature reads, formats and status side effects |
| [INA219](https://www.ti.com/lit/ds/symlink/ina219.pdf) | Shunt/bus units and calibration-dependent current/power registers |

The old `otma-fpga-bringup` URL redirects to `pp-sp-reference-design`.
Reconcile the older workbook and DDR README with measured mappings before reusing assignments.
Do not import v3 ModPrsL or GPIO-expander pins into v2 constraints.
The two boards use different FPGA families and external hardware.

The [acquisition ledger](../evidence/external-acquisitions.tsv) preserves detailed observations, including failed and superseded acquisitions.
A private corpus register identifies vendor documents, recovered SDKs, DLLs, and firmware evidence. Public sources from it are cited in `evidence/external-acquisitions.tsv`.
Those original packages are not included here.
Their register entries do not grant redistribution rights.

Records derived from Microsoft software or from the factory configuration image are not part of this release.

## Additional October 26 leads

| Source | Pinned identity or role |
| --- | --- |
| [OCS original specification](https://www.opencompute.org/documents/microsoft-ocs-v2-tray-mezzanine) | Microsoft version 2.0, October 30, 2014; distinct host modes and connector signal tables |
| [racerxdl PCIe example](https://github.com/racerxdl/pcieledblink/tree/b7cd022968aeaa7b0a0102ba47fe6ba2d3aaab17) | Independent Gen1 x1 source; no repository-level license established |
| [Community Linux driver](https://github.com/j-marjanovic/pp-sp-linux-driver/tree/aaf043ed50befd2f23a8faf77294604050e597c6) | GPLv2 C/header notices; different reference ABI and static lifetime defects |
| [MLE ERD overview](https://www.missinglinkelectronics.com/devzone/docs/npapdemo/erd_overview/erd_overview.html) | ERD 105, two 10G links; maturity labels conflict |
| [MLE changelog](https://www.missinglinkelectronics.com/devzone/datasheet/npap/npap_datasheet/npap-changelog/) | January 2026 Storey Peak design entry; physical bring-up unverified |

The [sweep register](../evidence/2026-10-26-sweep/sources.json) records acquired hashes, versions, licenses and failed requests.
A public page or changelog entry does not establish public source-package access.
