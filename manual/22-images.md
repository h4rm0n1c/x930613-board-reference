# Firmware images and recovery

These 14 retained profiles have saved card-trial evidence and verified SOF identities.
They are bounded laboratory images, not production-qualified applications.
The SOF files and compiled host binaries are not distributed here.
The [machine-readable catalog](../evidence/2026-10-26/images.json) records hashes, interfaces and tool identities.

## Application profiles

| ID | Purpose | ABI; BAR0 | Required limit |
| --- | --- | --- | --- |
| R07 | Recovery, DDR startup health, control and events | 0.7; 4 KiB | Gen1; original source-to-SOF binding UNKNOWN. |
| D128 | DDR integrity | 0.8; 4 KiB | Frozen 16-byte DMA profile; 2,032-byte maximum command; first 1 MiB IOVA. |
| N80 | Raw QSFP PRBS and die temperature | 0.10; 16 KiB | Raw serial data; no Ethernet qualification or qualified DMA profile. |
| P11 | Standalone packet lifecycle | 0.11; 16 KiB | Known retained lane-7 drop causes strict batch 34 failure. |
| C11 | Combined DDR, packet and temperature | 0.11; 16 KiB | Alternating tests only; small timing margins and incomplete vendor timing coverage. |

All five application profiles expose PCIe `1172:0001` and a 32-KiB BAR2.
The ABI and image ID do not uniquely identify SOF bytes.
P11 and C11 have the same ABI but different capabilities and hashes.
R07 is the exact `baseline-abi07.sof`, not the neighboring `candidate.sof`.

D128 requires its frozen native128 helper.
C11 requires the corrected control reader from its `host-fix` directory.
The older C11 reader rejects its 16-KiB BAR0.
Stop packet operation before the qualified VFIO DMA workflow.
Do not substitute a newer source helper without validating the complete profile.

## Finite diagnostic profiles

These images provide no PCIe endpoint, CATP ABI or host BAR.
Each replaces the application during its finite observation.
Use its matching Tcl reader and decoder.

| ID | Use | Boundary |
| --- | --- | --- |
| BRD1 | External telemetry publication | Local register interface; no PCIe integration. |
| QSID | NIC DAC identity and checksums | Guarded pointer reads; no page or control write. |
| QSRD | Module management presence and cage labels | Current-address data is not full identity. |
| I2CR | Known-address management discovery | Fixed address set; no blind scan. |
| U5 | Corrected TMP411 pointer reader | Use the corrected `u5-nack` image, not the older failed `u5` image. |
| CLK24 | Clock registers 0 through 23 | Stored compressed; no configuration change. |
| CLK1 | Historical single clock-register probe | Prefer CLK24 for a complete snapshot. |
| PAD | Passive input-pad samples | Requires its own post-configuration BSDL; no EXTEST. |
| ACT | Finite input activity | Overflow truncates retained events; counters continue. |

BRD1's original archive omitted two Tcl files.
Exact copies were recovered and matched against the original review hashes.
The original archive was preserved unchanged.
CLK24 and CLK1 are stored compressed.
Extract into a fresh build directory and verify the uncompressed SOF hash before any reviewed load.
The catalog separately records compressed-container hashes.

## Exact SOF identities

Hashes below identify SOF bytes after decompression.

- **R07**: `8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477`
- **D128**: `e394a83f2beeed6e6b5a6b514fa99ea86b8f5b0d39b7912370f89df8327c871e`
- **N80**: `115c2112540cd95ad44e4ad9ad059d22027af2b30768941686c9637cac9d81bc`
- **P11**: `3a6802a0a2278b2a31d1c0a5aed851fbd89cd44316673118d760eaa415996834`
- **C11**: `4b42e9d9224a922fe0d448648a0ddc92c41387a2af3406db75e26d10ca0c96e5`
- **BRD1**: `24bde5c7304d2f7137ccea727539aaa8da58d05d2e946430668dbcd2de6a3ba8`
- **QSID**: `858c6ecad23bb4d22ae08a6dc8607414fcc54878e481dea9abfcd8dccee14026`
- **QSRD**: `be1c693cadab34575bbc2a0642236ede4cb3a0c8efc1708d58162f6eadf7ab15`
- **I2CR**: `c1229318b455abc386efb71ff04b8e7485ca0d5bbed97c62a317ded557fdf19c`
- **U5**: `c74523393a341f8ce59388a4e6728d302a6f20d84865cf463cf6acce9634a5a7`
- **CLK24**: `5f44e49dddc63624e08bb2c3f8687d69b953f05cd364f58bd6d60da651ea39fe`
- **CLK1**: `c11bff4a69f6f8b779fb873cf2c75be850564b761eaee3adf5e2dbfdc1f76a2b`
- **PAD**: `320794144034260ac8f849ce51bf5f32b7633cdea30d6d02e1188c921a85adb8`
- **ACT**: `a2f7f1d1a4f76a8d37b2bd164fde2ca6d323b645d8a0c410685a25634dbd06fa`

## Recovery boundary

R07 is the retained volatile rollback for these records.
Its original build binding remains UNKNOWN; no Git revision is inferred.
Frozen runners describe historical host conditions and require runtime review before reuse.
The catalog does not authorize programming.

Use [programming and recovery](04-programming.md) for ownership and BAR checks.
Never reload or unmap after uncertain post-GO DMA completion.
Restore the required driver mode, host policies and unrelated services after certain cleanup.
Health-event MSI does not establish DMA-completion delivery.

Evidence: [October 26 register](../evidence/2026-10-26/findings.json).
