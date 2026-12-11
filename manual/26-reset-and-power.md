# Reset, power and supervision

Use distinct names for power removal, configuration reload, PCIe reset, role reset and service inhibit.
Each operation has a different scope.
This map combines retained card captures, current source, community board records and vendor interfaces.
Current source does not establish the source of an older saved SOF.

| Mechanism | Owner | Scope and evidence | Unresolved connection or behavior |
| --- | --- | --- | --- |
| Slot supply removal | Host/platform | Supply loss can invoke FPGA power-on reset; board rail partition remains UNKNOWN. | Which branches retain power, including USB/JTAG? |
| Hot-swap cutoff | Candidate PU12 ES1010SI | COMMUNITY-CONFIRMED part assignment; vendor supports overcurrent latch-off and EN-controlled recovery. | Installed identity, pass-FET branch, EN owner and timing. |
| Regulator EN/POK | Board power controls | User-identified regulators expose enable and power-good interfaces. | Rail assignments and enable/power-good cascade. |
| Core-power control | Candidate EC7100VQI and power stage | Community BOM evidence. | Installed reference, voltage selection and enable owner. |
| External supervision | PU17 unidentified | Community marking70H has both regulator and watchdog-family interpretations. | Actual part and reset/feed connections. |
| nCONFIG | Board net at FPGA AK35 | CONFIRMED retained factory capture: high in8/8 samples. | External driver or pull-up; no reset waveform captured. |
| Configuration status | FPGA/status nets | CONF_DONE atAH6 is high in8/8 factory samples. | nSTATUS atAM5 has no qualified input cell in the inspected model. |
| PERST | Host, through reference inputs AB28/AC28 | Selected current source resets HIP/control through PERST and a startup delay. | Physical shared/independent routing and each image's scope. |
| Remote update | FPGA hard block and user logic | Vendor fallback architecture and stored-mode evidence. | Actual enable, timeout, feed and retry policy. |
| USB/JTAG | FT232H and command issuer | Card programming works; inspected bridge initialization leaves auxiliary GPIOs as inputs. | No direct FTDI-to-nCONFIG route established. |
| DDR reset | DDR IP and AFI domain | Current source holds the DDR external reset input deasserted. | Actual retention, pending work and ownership after host reset. |
| Thermal/application inhibit | Current supervisor | Source gates application/memory permission and retains clock-ready control. | Integrated policy and physical alarm routing. |
| Host fault containment | Current Linux driver | Failed MMIO stops access/BME; PCIe recovery requests framework reset. | Actual host reset method and surviving card state. |
| Clock loss | Clock sources, enables and reset logic | Can affect service readiness. | Complete clock-enable and reset dependencies. |
| Bus isolation / JP1 | U74 EN; jumper function unknown | U74 is a bus repeater, not an established whole-card reset controller. | EN and jumper routes. |

CONFIRMED current source: PERST and boot_reset_done form the selected HIP reset.
The boot delay does not restart merely because PERST changes.
Qsys uses HIP nreset_status for host control and pipelines.
The DDR controller receives the board clock and a constant deasserted external reset.
Native and temperature acquisition use separate board-clock reset release paths.
Their host interfaces have separate reset handling.
These connections do not prove retention through an actual reset event.
Preserve DMA uncertainty and memory ownership across host recovery.

CONFIRMED vendor capability: ES1010SI can latch its external pass FET off after timed overcurrent.
EN controls latch recovery.
POK reports undervoltage at ISEN+; CLTIM supplies the overcurrent-latch indication.
This capability is separate from an FPGA watchdog.
The card's actual branch, EN owner and timing remain UNKNOWN.

| Unidentified item | Evidence | Interpretation boundary |
| --- | --- | --- |
| U65 | User markingDG04AP0500; Storey BOM listsF DG06A/unknown; Pikes BOM describes a dual N-channel MOSFET with inconsistent part notes. | Related-board power-stage lead; our identity and connections remain UNKNOWN. |
| PU17 | Storey BOM lists70H; no own-card identity established. | Primary manufacturer tables support incompatible regulator and reset/watchdog interpretations. |
| U73 / near-flash part | Community markingsMX6 andAUPK U610. | Function remains UNKNOWN; no CPLD or sequencer assignment established. |

The [RP101 manufacturer table](https://www.nisshinbo-microdevices.co.jp/en/pdf/datasheet/rp101-ea.pdf), page32, assigns70H to the RP101N251B LDO.
The [Torex manufacturer table](https://product.torexsemi.com/system/files/series/xc6112.pdf), page24, also permits70H in the XC6111 reset/watchdog family.
Neither identifies PU17.
Its complete marking, package and documented pin roles must distinguish the candidates.
Watchdog-capable silicon does not alone establish an active heartbeat requirement.

The OCS mezzanine specification defines MEZZ_EN separately from PCIe reset.
It does not establish a corresponding Storey Peak PCIe-card connection.
Compare actual revisions and routing when applying Pikes Peak evidence.

Regulator identities from board markings and vendor documents:

| Reference | Part | Notes |
| --- | --- | --- |
| PU10, PU15, PU16 | EN2342QI | 4-A buck with integrated inductor; enable and power-good pins |
| PU8 | ER3105DI | 500-mA synchronous buck; the community BOM's ER2105DI is wrong for this card |
| PU13 | EY1602SI-ADJ | 50-mA adjustable linear regulator |

None of these has an I2C or PMBus interface.
Their output voltages, rails and enable wiring remain UNKNOWN.
Evidence: [power components](../docs/POWER_COMPONENTS.md).

No external watchdog or supervisory CPLD is established by the inspected material.
The incomplete inventory does not establish their absence.
Source reconciliation and digital observations remain available without meter or continuity probing.

Evidence: [source and capture joins](../evidence/2026-10-27-reset-power/findings.json),
[vendor acquisition record](../evidence/2026-10-27-reset-power/acquisitions.json),
and [marking ambiguity](../evidence/2026-10-27-reset-power/marking-evidence.json).
