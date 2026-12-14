# Remaining work

The platform target covers every usable card subsystem.
Keep each row open until its acceptance evidence exists.
The October 19 implementation snapshots remain unchanged.
Later card findings below supersede their older blocker descriptions.

| Area | Established result | Next required result |
| --- | --- | --- |
| Combined image | Bounded timing and alternating packet/DDR/temperature trial pass | Qualify sustained and simultaneous workloads with coordinated ownership. |
| PCIe and control driver | Gen3 x8 GoblinDMA at 2,850 / 3,496 MB/s one direction at a time; 60-round reset trial passes; one health-event MSI pass | Finish GoblinDMA v1.5 (counters, prefetch, host lifecycle, soak), then 2.5 direction batching for duplex; then qualify removal and recovery in a kernel driver. |
| Host data service | Bounded native128 integrity and cleanup pass | Implement a software queue over one command, DMA-API buffers, completion identity, cancellation and quarantine. |
| DDR | Startup qualification, exclusion, owned access and simulation-only application recovery operate | Qualify live retirement, corrected-error policy, scrub, free and session invalidation. |
| QSFP | Eight raw paths and bounded packets operate; NIC/Switch management buses identified | Correlate serial groups directly with cages; establish module sidebands and long-duration packet behavior. |
| External telemetry | Devices identified; finite BRD1 publication and voltage/shunt reads pass | Integrate shared host access, arbitration, coherent age/error publication and continuous operation. |
| Physical power/thermal coverage | Shunt scale and temperature settings captured | Use board sources and controlled correlations; preserve unknown rail/diode routes, absolute accuracy, safe limits and alarm routing. |
| Clocks | Clock snapshot and PCIe buffer identity/configuration captured | Resolve complete output/enable routes and independently calibrate frequencies where needed. |
| Boot | Saved straps show Active Serial/fast POR | Establish complete transition history, watchdog enable/timeout/feed ownership, retry decision and repeatable application cold start. |
| Settings | No application region established | Prove storage ownership before separately authorized persistence tests. |
| Configuration health | Internal CRC primitive fits; 67-bit detail format recovered | Integrate coherent fault capture, reporting and bounded containment. |
| GPIO, U74 and JP1 | LED operation and repeater identity known | Establish remaining routes through source review, saved scans and controlled passive observations. |
| Second HIP | X202 / AV2 block reaches only a lane-0 riser | x8/x8 bifurcation untested; host BIOS support UNKNOWN. Parked while one x8 link suffices. |

The user reports that bumping the card during QSFP removal caused link narrowing.
The later ten-minute x4 observation retained that state without sampled changes.
This account does not remove broader host/slot qualification requirements.
Do not turn a historical idle observation into the sole whole-card priority.

Use the [knowledge-gap map](23-knowledge-gaps.md) to choose a bounded next question.
Use the [image catalog](22-images.md) to identify exact trial applicability.
Evidence: [October 26 register](../evidence/2026-10-26/findings.json).

The [external sweep](25-external-research.md) adds source-backed clock/reset and host-mode distinctions.
It does not establish single-endpoint x16 operation or MLE's physical Storey Peak bring-up.
Use the independent driver's static defects as DMA queue requirements, not implementation patterns to copy.

Current user priority: boot topology and watchdog ownership.
The [boot reference](11-flash.md) records the new offline findings and remaining questions.
Use digital evidence and reviewed observations; physical meter probing is not a dependency.

The [reset/power map](26-reset-and-power.md) keeps external supervision, power enables and source reset domains alongside RSU policy.
PU17 remains unidentified despite regulator and watchdog-family marking matches.

The [AV1 host-model gate](https://github.com/h4rm0n1c/fpga-av1-encoder-research/blob/main/manual/27-av1-design.md) passed on limited content.
Independent long clips, encoder block fits and a card implementation remain open.
The [shared memory proposal](28-memory-sharing.md) needs service-gap and recovery validation.

The [integration lessons](32-integration-lessons.md) retain the unresolved host, memory and board acceptance boundaries.
[BUILD.md](../BUILD.md) records the build limitations of this release.
