# Configuration flash, boot, and settings

Use the [reset/power ownership map](26-reset-and-power.md) for mechanisms outside remote update.

CONFIRMED on this card: two complete 32-MiB flash readbacks are identical.
The readback used onboard USB/JTAG and the matching volatile serial flash loader.
The loader name is `sfl_enhanced_01_029070dd.sof`.
No configuration-flash replacement was required.

The programmer used a compatible MT25QL256AS x4 profile and reported silicon ID `0x19`.
The user later reported package marking `25Q256A 83E40`.
The complete order-code suffix remains UNKNOWN.
The operation was examine only.
A log message about serial flash loader programming refers to the volatile loader.
It does not alone mean a flash write occurred.

| Object | SHA256 |
| --- | --- |
| Canonical raw flash | `1821593f8430ff4d580cf4c87b58421c1bf114ae5845dc869b4f0d0d93f7c65f` |
| Readback JIC | `9e570f7140e4f041713291f512c7838cf9f4c78330d92c11df3209384c816a06` |

The original files remain in local evidence storage.
They are not published in this repository.

Parse JIC records by their lengths.
Do not remove a fixed community header length.
Our payload starts at byte 182; another example starts at byte 185.
The canonical raw conversion reverses each payload byte's bit order.
The conversion was checked against a known pair.

Factory selection policy, recovery ownership and application storage boundaries remain UNKNOWN.

CONFIRMED on retained card captures: 136 custom-image samples and eight factory samples show `MSEL[4:0]=10010`.
The owning post-configuration BSDL models identify all five input cells.
The [vendor table](https://docs.altera.com/r/docs/683665/current/stratix-v-device-handbook-volume-1-device-interfaces-and-integration/msel-pin-settings) defines Active Serial with fast power-on reset.
This setting permits serial x1 or x4.
The first 136 samples follow JTAG loading.
The eight factory samples preserve the recorded power-on fabric.
Neither set captures the power-on-reset waveform.
The nominal table voltage is not a measured voltage.

The configuration mode, serial width and identity of the two stored images are not established in this release.
Strap replay: [straps](../evidence/2026-10-26-boot/straps.json).

CONFIRMED vendor architecture: factory context prepares the next application launch.
The remote-update hard block does not implement a complete application retry policy.
Factory reads expose pending update settings; application reads expose active control settings.
A JTAG-loaded image does not independently establish factory or application context.
A pending AnF value does not identify the currently running image.

An enabled watchdog starts before application DDR qualification or host enumeration necessarily completes.
A read-only status reader does not service that watchdog.
Preserve raw reason and timer fields until context and timing bounds are established.
Two stored images do not prove automatic retry or loop prevention.

The current Linux driver's 250-ms watchdog polls health events.
It is separate from the FPGA remote-update watchdog.
MSI-plus-watchdog binding does not qualify autonomous boot recovery.

Next establish factory timer enable, timeout, feed owner and failure response.
Review cold-start captures before any JTAG replacement.
Adding a reader through JTAG does not preserve the original factory execution context.
Physical meter or continuity probing is not a practical dependency.


CONFIRMED on this card: a later full-slot factory boot enumerated `1414:b100` at Gen2 x8.
An earlier riser boot enumerated `1414:b101`.
These observations do not establish the cause of their identity difference.
See the [October 26 evidence register](../evidence/2026-10-26/findings.json).
Do not assume unused-looking flash is free for settings.
Do not write FRU or EEPROM storage.
Persistent programming requires a separate explicit instruction and verified backups.

An isolated boot-status reader fits the exact FPGA with zero user I/O.
Its functional netlist passes 295 reads against a serial hard-block model.
It has not read live boot state.
An isolated configuration-CRC primitive also fits with zero user I/O.
Neither result proves integrated boot recovery.

CONFIRMED vendor/source evidence: Stratix V error detail uses 67 bits.

| Bits | Meaning |
| --- | --- |
| 66:35 | Syndrome |
| 34:19 | Configuration-frame address |
| 18:9 | Double-word location |
| 8:7 | Byte offset |
| 6:4 | Bit offset |
| 3:0 | Error type |

Types 0, 1, 2 and 15 identify none, single-bit location, adjacent-double location and other errors.
Retain unrecognized values as unknown.
This address is not a DDR page.
Detection, coherent detail capture, correction and reload policy remain separate requirements.

Evidence: [flash readback](../docs/ENGINEERING_2026-10-18_FLASH_READBACK.md), [boot reader](../docs/BOOT_STATUS_READER.md), and the boot ownership record, which is not published (pending legal review).
