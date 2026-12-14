# Provenance

This repository is an independent implementation.
It is not clean-room work, and it does not claim to be.

## Sources of knowledge

| Source | Use | Label in records |
| --- | --- | --- |
| Measurements on one X930613-001 card | Board facts and hardware results | CONFIRMED |
| Public community projects and reports | Pin maps, BOM and comparison | COMMUNITY-CONFIRMED |
| Intel and component vendor documentation | Device and interface behaviour | Cited per statement |

The wider research also analysed the card's factory configuration image and Intel Quartus Prime 25.1 Standard files.
It also analysed a Microsoft host library from a public third-party repository.
Those analyses informed some design choices and test plans.
From the factory image analysis this release contains only the PCIe transceiver settings and the Gen3 equalisation table described below.
It does not contain other decoded factory facts, decompiled code, decoded vendor tables, firmware bytes, vendor binaries, generated IP or bitstreams.
It does not contain results that depend on a modified Quartus fitter.
Timing, placement and resource results from unmodified Quartus runs of our own designs are included as engineering records.
Some of those results locate paths inside Intel IP.
They describe our builds; they are not a characterisation or rating of Intel's tools or IP.

Software, RTL and documentation were developed with substantial AI assistance, under the author's direction and review.

## Retrospective screening

On 2026-12-11 every file was taken from a pinned Git revision through an explicit allowlist.
Recorded rules made the only changes.
Each file was screened for vendor licence headers, generator banners, decompiler output, credentials, serial numbers and binary formats.
On 2026-12-12 a recorded reduction removed the restricted material named above, and each removal is logged.
This screening and reduction are evidence about the contents.
They do not make the work clean-room, and they do not replace a clean-room process.

## PCIe transceiver settings and Gen3 equalisation table

Chapter 05 and `hardware/platform/project/gen3_eq_params.txt` publish six transceiver settings and a Gen3 equalisation request table.
They are values that worked on our card. They are not a vendor specification, and it is UNKNOWN which of them is necessary.

They were found by comparing configuration bits, offline:

1. The factory configuration image was read from our own card's flash. It is not published.
2. With unmodified Quartus Prime 25.1 Standard we assembled test images from copies of one of our own fitted designs.
   Each test image changed one documented transceiver or hard IP setting through the Quartus Tcl atom interface.
3. Comparing the test images with each other located each setting's configuration bits.
4. Reading those bits in the factory image gave its value for each setting.
5. Builds with the decoded values, set through ordinary QSF assignments and documented hard IP parameters, reproduced the factory bits.

The bit locations, the decoder and the factory image are not published.
The published result is a list of ordinary Quartus assignment values.

## Withheld records

A link or claim source marked "(not published)" names a record that this release withholds.
"(unpublished research)" marks a repository that is not published.
The reason follows the mark.

Historical records use two path markers.
`<corpus>` marks a path in the private research archive of external sources.
`<archive>` marks a private store of card logs and session records.
Neither location is published.
