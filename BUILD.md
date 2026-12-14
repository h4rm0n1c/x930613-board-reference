# Build

This page gives the build procedures.
It separates the platform components that you can build from this repository from the material that is documentation only.
The build targets never program the card.
Read [the safety chapter](manual/02-safety.md) before a separate hardware load.

## Buildable platform components

| Output | Command | Tool state | Release check |
| --- | --- | --- | --- |
| Simulations and host tests | `make check` | No Quartus | PASS, 2026-12-12 |
| LED bring-up image | `make led-build` | Unmodified Quartus 25.1std | PASS, 2026-12-12: Worst setup +6.725 ns (slow 900 mV 85 C); 95 s |
| PCIe platform control image, hard IP X0, Gen2 x8, default transceiver settings | `CATAPULT_PCIE_XCVR=quartus make platform-build` | Unmodified Quartus 25.1std | PASS, 2026-12-12: HIP X0 Gen2 x8, Quartus default transceiver settings (no XCVR assignments); worst setup +0.326 ns, hold +0.037 ns; 7,534 ALMs, 32 RAM blocks; 549 s. Card link UNTESTED |
| PCIe platform control image, hard IP X0, Gen2 x8, card transceiver settings | `make platform-build` | Unmodified Quartus 25.1std | PASS, 2026-12-14: HIP X0 Gen2 x8 with the six chapter-05 settings, applied per the fit report; worst setup +0.365 ns, hold +0.042 ns; 7,530 ALMs, 32 RAM blocks; 557 s. One card load: Gen2 x8 |
| PCIe probe image, hard IP X202, default transceiver settings | `scripts/build-pcie-x1.sh` with the optional community shim | Unmodified Quartus with an `LD_PRELOAD` shim | Not rebuilt for this release |
| Lab control driver | `make driver-build` | Kernel headers | PASS, 2026-12-12: Module built, not loaded; 2 s |

A successful build is not a card result.
The 2026-12-12 release check built the platform image with the Quartus default transceiver settings.
One load on the card trained Gen2 x2 instead of x8 ([record](evidence/2026-12-12-default-settings/findings.json)); the link width is unresolved.
Since 2026-12-14 the default build (`CATAPULT_PCIE_XCVR=card`) appends the six card settings from [chapter 05](manual/05-pcie.md).
One image from this build trained Gen2 x8 on the card in one load ([record](evidence/2026-12-14-card-settings/findings.json)).
See [LIMITATIONS.md](LIMITATIONS.md).

## Documentation-only material

| Material | Why it does not build here |
| --- | --- |
| Combined DDR, QSFP, temperature and DMA images | A private card-image builder combined them; it reads inputs that this release does not contain |
| Gen3 x8 DMA and GoblinDMA platform images | Same builder. Their Gen3 equalisation table is published in `hardware/platform/project/gen3_eq_params.txt` |
| Gen3 x8 probe design | Not in this release; it was derived from an Intel example design |

The RTL, constraints and Qsys component definitions for the combined images are in this repository.
The project file that combines them is not.
The records of those images are design history: they show what was built and measured, not a procedure that you can repeat from this repository.

## Prepare the host

1. Install the host tools in [DEPENDENCIES.md](DEPENDENCIES.md).
2. Install Quartus Prime Standard 25.1std with Stratix V support for image builds.
3. Set `QUARTUS_ROOTDIR` to the `quartus` directory of that installation.
4. Run `make check` and make sure it passes.

## Build the LED image

```sh
make led-build
```

The output is `build/led_bringup/output_files/led_bringup.sof`.
The script prints the setup slack and the SHA-256 value of the image.
The image drives LED0 from the 125 MHz board clock at pin M23.

## Build the PCIe platform image

Generate the Qsys system without a fit first:

```sh
make platform-generate
```

Then compile:

```sh
make platform-build
```

The default target is hard IP X0, which is the full-slot link path, at Gen2 x8.
The build reads the PCIe example design and IP from your Quartus installation.
It derives the endpoint system from `ep_g1x1.qsys` and generates all Intel IP in `build/`.
`scripts/pcie-hip-x0.py` moves the PCIe ports to hard IP X0.
By default it appends the six card transceiver settings; `CATAPULT_PCIE_XCVR=quartus` leaves the Quartus defaults.

| Variable | Default | Effect |
| --- | --- | --- |
| `CATAPULT_PCIE_HIP` | `x0` | `x202` selects the hard IP used before 2026-11-10 and needs the shim |
| `CATAPULT_PCIE_XCVR` | `card` | X0 only. `card` appends the six transceiver settings of chapter 05; `quartus` keeps the Quartus defaults |
| `PLATFORM_LANE_MASK` | `x8` | `x1` removes lanes 1 to 7 |
| `PLATFORM_DDR_DMA_TARGET` | `0` | Disabled in this release: `1` stops with an error, because the DMA platform needs an unpublished builder |
| `PLATFORM_PCIE_LINK_PROBE` | `0` | Disabled in this release: `1` stops with an error, because its SignalTap file is not published |
| `PLATFORM_GENERATE_ONLY` | `0` | `1` stops after Qsys generation |
| `SV_SECOND_PCIE_HIP_SHIM` | unset | Path to the community `preload_me.c`; X202 only |

The platform project sets fitter seed 2.

## Build the lab control driver

```sh
make driver-build
```

This compiles the module against the headers of the running kernel.
It does not load the module.

## Build practice

| Practice | Reason |
| --- | --- |
| Fix failing paths by structure first | Our designs met timing more reliably after structural fixes |
| Set `preserve` and turn off `AUTO_SHIFT_REGISTER_RECOGNITION` on synchronizer registers | Quartus can implement a register chain as shift-register RAM; Intel documents this option |
| Keep window and ownership checks off wide data-register enables | These checks were on the failing paths of our designs |

## Reproducibility notes

- Quartus output is not byte-identical between hosts. Compare timing and resource reports, not SOF hashes.
- The recorded hardware images were built from development trees. A recorded image hash does not identify a commit in this repository.
- This repository contains no bitstream.
