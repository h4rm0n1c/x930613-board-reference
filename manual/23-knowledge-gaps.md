# Knowledge gaps and resolution methods

We can load reviewed logic, use qualified DDR pages, exchange bounded PCIe payloads and exercise all eight raw QSFP paths.
We can identify the principal management devices and recover through the saved ABI 0.7 image.
Sustained application services remain incomplete.

Separate missing board facts from software implementation and hardware qualification.
A source mapping can avoid unnecessary tracing.
It cannot replace this card's performance or fault-recovery measurements.

| Missing fact or result | How to obtain it | Completion boundary |
| --- | --- | --- |
| QSFP presence and sidebands | Inspect published v2 maps, then compare reviewed input-only captures under controlled module-presence changes. | Repeatable changes identify candidates; corroborate the net before driving any output. |
| Direct serial-group cage identity | Use a known remote signal or suitable loopback with fixed physical labels. | Demonstrate which serial group responds; management ACK alone is insufficient. |
| Complete clock and reset routes | Reconcile source/package maps, configuration fields and saved scans. Use counters against a qualified independent reference; otherwise retain nominal frequencies. | Name each source, destination and enable with its evidence. |
| Monitored power coverage | Use recovered board evidence and controlled workload/telemetry correlations. Correlation alone does not establish total-card coverage. | Distinguish sensed-rail power from total-card input. |
| Remote-diode location and accuracy | Use recovered routing evidence and controlled thermal responses. Preserve unknown location and absolute accuracy where independent evidence is absent. | Record validity, location and calibration limits separately. |
| PCIe Gen3 platform and bifurcation | Gen3 DMA runs on the card (2026-11-12); test whether Intel default presets train. Test x8/x8 only after host BIOS support is known. | Platform ready and DMA integrity at Gen3 x8; enumerate a second root function before any dual-link claim. |
| Sustained DMA service | GoblinDMA rings pass sizes, integrity and reset trials one direction at a time; both directions at once fall to about 1 GB/s each. | Restore duplex throughput; retain ownership after uncertain completion; demonstrate recovery before release. |
| Runtime DDR retirement | Use reviewed ECC controls after simulation and drain/ownership review. | Verify event/map changes, disarm and unaffected-page integrity. |
| Continuous telemetry | Integrate BRD1 with a versioned window and exclusive bus lease. | Demonstrate coherent age, stale/error behavior and host coexistence. |
| Autonomous boot | Replay saved straps. Review cold-start observations before any JTAG load. | Establish image context, watchdog ownership and recovery policy. |
| Persistent settings | Establish application-owned storage first. | Later authorized tests cover defaults, corruption and recovery. |

Current priority: establish boot topology and watchdog ownership.
Physical meter or continuity probing is not a practical dependency.
Use retained captures, recovered sources, controlled offline builds and reviewed digital observations.

INFERRED method: finish source reconciliation before another pin-discovery experiment.
A controlled QSFP-presence comparison is a small candidate experiment, not a guaranteed mapping result.
A null result is valid evidence.

The most broadly useful engineering increment is sustained DMA with reliable ownership.
The existing external telemetry publisher is another reusable integration increment.
Neither requires complete reconstruction of every factory program.

Use factory reverse engineering only against a named design question.
Preserve unresolved program ownership instead of assigning speculative service names.
The complete manual can document unknowns now.

Evidence: [October 26 register](../evidence/2026-10-26/findings.json) and [source review](16-sources.md).

The [boot reference](11-flash.md) now establishes captured Active Serial/fast POR straps.
Complete factory transition history and watchdog ownership remain open.

Thermal, routing and fit questions remain open.

The [AV1 model](https://github.com/h4rm0n1c/fpga-av1-encoder-research/blob/main/manual/27-av1-design.md) passed its recorded gate on limited content.
Its encoder fit, longer independent content and physical qualification remain open.

