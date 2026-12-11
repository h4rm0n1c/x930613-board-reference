# BRD1 local telemetry interface

CONFIRMED on this card: the isolated BRD1 producer completes one finite sensor/monitor batch.
Its real local registers were read through the reviewed JTAG observer.
This interface has no assigned PCIe BAR address or whole-card capability entry.
Do not guess a BAR offset from this table.

The local window is 64 bytes with aligned 32-bit reads.
Writes are ignored; unaligned or simultaneous read/write operations return zero.
The interface runs in the board clock domain and is not a CDC bridge.

| Offset | Field |
| --- | --- |
| `0x00` | Magic `0x31445242`, BRD1 |
| `0x04` | Format revision 1 |
| `0x08` | Nominal board-clock frequency in Hz |
| `0x0c` | Status |
| `0x10` | Signed remote Q4 in upper 16 bits; signed local Q4 in lower 16 bits |
| `0x14`, `0x18` | Temperature sequence and age in cycles |
| `0x1c` | Device, manufacturer, conversion-rate and configuration bytes, high to low |
| `0x20` | Signed shunt raw in upper 16 bits; bus raw in lower 16 bits |
| `0x24`, `0x28` | Monitor sequence and age in cycles |
| `0x2c` | Calibration in upper 16 bits; monitor configuration in lower 16 bits |
| `0x30` | Saturating error count |
| `0x34` | Stale limit in board cycles |
| `0x38` | Startup guard in board cycles |
| `0x3c` | Poll delay in board cycles |

| Status bits | Meaning |
| --- | --- |
| 0 | Local temperature valid |
| 1 | Voltage group valid |
| 2 | Remote qualified; always zero in this implementation |
| 3 | Lease enabled |
| 4 | Batch busy |
| 5 | Monitor overflow |
| 6 | Temperature sensor shutdown |
| 7 | Extended temperature mode |
| 11:8 | Last error |

Q4 temperatures are Celsius multiplied by 16.
The publisher normalizes standard and extended sensor formats.
Age starts at read completion, not the analog conversion instant.
Default startup guard and poll delay are one second; the stale limit is two seconds.
A group publishes atomically with its own sequence and saturating age.
Failed refresh invalidates that group and retains its previous data and sequence.
Groups need not represent simultaneous analog measurements.

| Error | Meaning |
| --- | --- |
| 0 | Success |
| 1 | Denied request |
| 2 | Idle deadline |
| 3 | Active deadline |
| 4 | Arbitration loss or unexpected low |
| 5 | Address or pointer NACK |
| 6 | STOP not released |
| 7 | Reserved |
| 8 | Unrecognized temperature identity |

Last error remains sticky; cumulative errors saturate.
Only board reset clears these error records.
Identity bytes alone do not qualify an invalid group.

The sensor reader allows documented TMP411 and monitor registers only.
It has no EEPROM-data, clock-control, configuration-write, automatic-retry or bus-clear operation.
The default nominal bus rate is 10 kHz, with a 100-ms transaction deadline at 125 MHz.
Withdrawing the lease invalidates both groups and drains at most the current transaction.
No further transaction starts after lease withdrawal.

Applications must provide exclusive bus ownership and a reviewed ordered read transport.
A quiet bus or released STOP does not prove the host will remain idle.
Remote values remain separate diagnostic data until physically qualified.
Use the [management conversion rules](10-management.md) for current and monitored-rail power.

Evidence: [October 26 register](../evidence/2026-10-26/findings.json).
