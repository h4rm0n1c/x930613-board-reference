# Known limitations

This page lists what this release does not establish and what it does not contain.
The open engineering work for each subsystem is in [chapter 15](manual/15-open-work.md).
The method for each knowledge gap is in [chapter 23](manual/23-knowledge-gaps.md).

## Scope of the evidence

| Limitation | Effect |
| --- | --- |
| One card and one host | Results can differ on another card, board revision, slot or BIOS |
| Hardware results are dated records | A later source change can invalidate an earlier measurement |
| Recorded images were built from development trees | A recorded image hash does not identify a commit in this repository |
| Some records are withheld | A claim or link can name a record marked "not published"; see [PROVENANCE.md](PROVENANCE.md) |
| Simulation and fit results are not card results | [VALIDATION.md](VALIDATION.md) keeps them in separate classes |

## PCIe transceiver settings

Every hard IP X0 result on the card, at Gen2 and at Gen3, used images with six non-default transceiver settings.
The Gen3 images also used a non-default equalisation request table.
This release withholds those values.

The X0 images that this release builds use the Quartus default values.
Those images compile and meet timing.
On 2026-12-12 the default-settings platform image was loaded once on our card, freshly reseated in the x16 slot.
It trained and enumerated at Gen2 x2 and held for 60 s, while the factory image had trained x8 in the same seating minutes before.
The width loss is UNRESOLVED. Its cause is UNKNOWN.
BAR, MMIO, interrupt and DMA operation with the default settings are UNTESTED. So are repeatability and Gen3.
An earlier load on a badly seated card trained Gen1 x4.
See the [record](evidence/2026-12-12-default-settings/findings.json).
Establish the settings by experiment on your own card before you depend on the link.

Throughput and latency figures measured with the withheld settings are omitted throughout this release and marked "(card figure omitted)".

The hardware records keep the measured link results.
They describe the images that were measured, not the images that this release builds.

## Build reproducibility

| Item | Status |
| --- | --- |
| LED image | Rebuildable with unmodified Quartus 25.1std; see [BUILD.md](BUILD.md) |
| PCIe platform control image, hard IP X0 | Rebuildable with unmodified Quartus 25.1std and default transceiver settings; on the card it trained Gen2 x2 (one load); width loss unresolved |
| PCIe probe image, hard IP X202 | Rebuildable with the community `preload_me.c` shim, which is not included; probe settings are Quartus defaults |
| Gen3 x8 probe image | Not in this release |
| Combined DDR, QSFP, temperature and DMA images | Documentation only; the card-image builder is not published |
| Gen3 x8 DMA and GoblinDMA platform images | Documentation only, for the same reason |

A public builder for the combined images needs three replacement inputs.
These are the PCIe transceiver and equalisation settings, the Intel example constraint file and the community DDR pin file.
Replacements must come from experiment, from Intel documentation, or from files that this project may publish.

## Functional limitations

| Area | Limitation |
| --- | --- |
| Simultaneous workloads | Packet, DMA and DDR traffic are not qualified at the same time |
| Host driver | The lab control driver is not a production driver; it has no queued DMA |
| PCIe recovery | Recovery after an endpoint stall is a manual procedure; a host freeze has no proved single cause |
| DDR | Live retirement, corrected-error policy, scrub and session invalidation are not qualified on the card |
| QSFP | Module sidebands, optical modules and long-duration packet traffic are not qualified |
| Telemetry | Continuous operation and shared host access are not integrated |
| Power and thermal | No validated thermal limit, fan curve or absolute power accuracy |
| Boot and flash | This project never writes configuration flash; the configuration mode, selection policy and identity of the stored images are not established in this release |
| Second hard IP | x8/x8 bifurcation is not demonstrated |
| Board routes | U74, JP1 and some clock and GPIO routes remain UNKNOWN |

## Withheld material

These items are outside this release:

- configuration flash images, factory data and bitstreams;
- facts decoded from the factory configuration image, including the PCIe transceiver and equalisation settings, the hard IP identity map, configuration and PLL decodes, and the identity of the stored images;
- material derived from Microsoft software;
- results that depend on a modified Quartus fitter;
- Quartus and Intel IP benchmarking, characterisation and comparison results;
- vendor documents, Intel IP and generated Quartus databases;
- the partial reconfiguration shell and the encoder and fabric research that use this platform.

Where withheld material removed a result, this release states the gap.
It does not replace the result with an unsupported statement.
A link to a withheld record shows "(not published)" or "(unpublished research)".
