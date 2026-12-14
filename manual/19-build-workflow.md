# Source-to-build workflow

These commands do not load the FPGA.
They can require substantial CPU time, memory, and disk space.
[BUILD.md](../BUILD.md) states which images this release can rebuild.

Check the repository first:

```sh
make docs-check
```

Run the focused queue simulation before a complete build:

```sh
make sim-dma-host-pipeline
```

Run the complete host validation:

```sh
SIM_JOBS=8 make check
```

Do not force multiple large simulations to run concurrently.
The worker count does not remove the heavy-simulation lock.

Generate the PCIe platform system without fitting, then compile it:

```sh
make platform-generate
make platform-build
```

Inspect the emitted address map, pins, and clock plan before the fit.

The combined packet, temperature, PCIe and DDR images used a private builder.
That builder is not published; see [LIMITATIONS.md](../LIMITATIONS.md).
The lessons below come from those builds.

The build emitter selects eight Quartus worker threads.
Hard IP X202 builds use the community process-preload shim named by `SV_SECOND_PCIE_HIP_SHIM`.
The shim enables the known second-HIP placement option.
The default hard IP X0 build does not use it.
It does not patch the installed Quartus executable.
This remains a compatibility workaround.
It is not proof of vendor support for the complete design.

The Gen3 DMA image runs a 250-MHz domain with almost no timing margin.
On 2026-11-12, seed 5 met timing by 0.003 ns; seeds 1 and 4 failed.
Expect to try several seeds.
Quartus 25.1 built a three-stage, 80-bit synchronizer as shift-register RAM.
Set `preserve` and `AUTO_SHIFT_REGISTER_RECOGNITION OFF` on synchronizer registers.
Keep window and ownership checks off the enables of wide data registers.
Evidence: [Gen3 DMA register](../evidence/2026-11-12-gen3-dma/findings.json).

Seed changes did not fix Intel's AVMM DMA at 250 MHz.
Replacing it with GoblinDMA gave setup +0.275 ns without seed search.
Fix failing paths by structure first; treat seed sweeps as a last resort.
Every platform build now runs a timing audit after the fit.
It reports thin margins, unconstrained clock crossings and dead constraint filters.
Evidence: [GoblinDMA register](https://github.com/h4rm0n1c/goblindma/blob/main/evidence/2026-11-16-goblindma/findings.json).

The build command alone does not establish load eligibility.
Use the [acceptance checks](14-validation.md) and exact-image review tools before any separate hardware action.
Do not start a hardware test from these commands automatically.

For a first electrical check, use the constrained LED build instead:

```sh
make led-build
```

This command also builds only.
A complete first-load procedure needs the particular host topology, image review, and recovery evidence.
Do not substitute a generic programmer command for that review.

Evidence: [Makefile](../Makefile), [BUILD.md](../BUILD.md) and [queue simulation](../scripts/sim-dma-host-pipeline.sh). The combined card-image builder is not published; see [LIMITATIONS.md](../LIMITATIONS.md).
