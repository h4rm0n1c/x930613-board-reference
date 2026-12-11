# PCIe idle-operation observation

2026-10-25. Host: Linux `6.12.90+deb13.1-amd64`.

**CONFIRMED on our card:** Gen1 x4 remained responsive for a ten-minute sampled interval.
The endpoint already reported x4 before observation began. The preceding recovery record reported x8.
**User-reported cause:** bumping the card while removing a QSFP module caused the narrower link.
Attribution added 2026-10-26; the original archived measurements remain unchanged.

| Item | Observed result |
| --- | --- |
| Interval | 07:51:35–08:01:35 UTC |
| Samples | 121, every 5 seconds; elapsed 600.000 seconds |
| Largest sample gap | 5.000 seconds |
| Endpoint | `0000:02:00.0`, `1172:0001`, below root `0000:00:03.0` |
| Link | Both ends: 2.5 GT/s, x4 throughout; root Data Link Active throughout |
| Control driver | `catapult-control`, bound throughout; MSI-requested plus watchdog polling |
| Control identity | ABI 0.7; image ID `0x02000003` |
| Health | `0x00000f03` throughout; no attribute-read error |
| DDR capacity | 3 bad pages; 1,048,573 usable pages throughout |
| Events | Queue empty; dropped/rejected counters zero; IRQ count zero throughout |
| Endpoint command | `0x0406` throughout; existing memory decode and bus mastering retained |
| Root AER | Uncorrectable `0x00004020`; correctable `0x00000001`; root status zero throughout |
| Linux AER counters | Zero and unchanged throughout |
| Kernel messages | No card, PCIe/AER or aacraid message in the captured observation interval |
| Host coexistence | Adaptec remains on aacraid; XFS RAID mount and at24 binding preserved |

## Method

The observer read PCI configuration fields, Linux link attributes and existing driver attributes.
The driver ABI, health and page-count attributes issue bounded read-only MMIO.
Cached driver event counters and before/after event history were also captured.
The existing event watchdog remained active.

No image load, event test, DMA request, retrain, reset, driver rebind or power-policy write was issued.
No PCI configuration, AER-clear, I2C, flash or EEPROM write was issued by the observer.
No physical manipulation was requested during the interval.

The original kernel capture used conflicting `dmesg` options and failed.
Its error output is preserved. Corrected `dmesg --raw` captures succeeded.
The retained kernel history covers the start of observation.
The analyzer selects interval messages using estimated kernel time, with a one-second boundary tolerance.

## Interpretation

This establishes bounded control responsiveness and a sampled Gen1 x4 link on this host.
It does not establish Gen1 x8 stability, Gen2 operation, DMA throughput or low-power behavior.
The loaded interface identifies ABI and image ID; neither uniquely identifies SOF bytes.
No new source-to-SOF association or image readback was established.

Five-second sampling can miss short transitions between samples.
An unchanged latched error bit can hide recurrence of the same error.
Root AER reporting was disabled. Zero Linux counters do not prove zero physical errors.
Regular control reads and the watchdog mean the link was not electrically idle.
No interrupt was requested, so this run adds no MSI-delivery qualification.

The user supplied the physical explanation for narrowing: the card was bumped during QSFP module removal.
Retain that account with the measurements. Broader host/slot qualification remains separate work.

## Evidence and validation

Durable archive: `<corpus>/docs/pcie-idle-observation-20261025/`.
Machine-readable result (internal record, not published).

The archive contains all 121 timestamped samples, before/after PCIe reports,
kernel captures, driver event history, host coexistence records and exact observer source.
`analyze.py` replays saved files without hardware access.
`SHA256SUMS` identifies every archive member except itself.
No external URL applies; these are local measurements. Sources were not modified after execution.

Checks: observer/analyzer syntax, sample count/order/duration, read errors,
link states, root activity, driver states, kernel coverage, coexistence and archive hashes.
No RTL or maintained software changed. No Quartus build, simulation or full `make check` was needed.
