# Dependencies and toolchain

This page lists every tool and external input that the build, simulation and test targets use.
The versions are the versions used for the recorded results.
Other versions are untested.

## Host tools

| Tool | Tested version | Needed by | Source |
| --- | --- | --- | --- |
| Bash | 5.2 | All scripts | Distribution package |
| GNU Make | 4.4.1 | `make` targets | Distribution package |
| Python | 3.13, standard library only | Tests, generators, readers | Distribution package |
| GCC | 14.2 | Host tools, Verilator models, driver | Distribution package |
| Icarus Verilog | 12.0 | `make sim` | Distribution package |
| Verilator | 5.032 | `make sim` | Distribution package |
| Linux kernel headers | Running kernel | `make driver-build` only | Distribution package |
| Quartus Prime Standard | 25.1std.0 Build 1129, unmodified | `make platform-build`, `make platform-generate` | Intel download |
| Stratix V device support | 25.1std | Same as Quartus | Intel download |

`make check` needs no Quartus installation.
No target needs network access.

## Quartus

Set `QUARTUS_ROOTDIR` to the `quartus` directory of the installation.
If it is not set, the scripts use the directory of `quartus_sh` on `PATH`.

```sh
export QUARTUS_ROOTDIR=/opt/intelFPGA/25.1std/quartus
```

The build uses an unmodified Quartus installation.
Do not apply a patch to an installed Quartus file.

## Intel material generated at build time

This repository contains no Intel source, IP or example design.
The build reads these files from the user's own Quartus installation:

| Installed file or IP | Use |
| --- | --- |
| `ip/altera/altera_pcie/altera_pcie_sv_hip_avmm/example_designs/ep_g1x1.qsys` | Starting point for the endpoint Qsys system |
| `altera_pcie_sv_hip_avmm` and related PCIe IP | PCIe hard IP wrapper |
| `altera_xcvr_generic` | Transceiver support files for the PCIe hard IP |
| Avalon bridge, clock bridge and reset bridge IP | Qsys interconnect |
| `ip-make-ipx`, `qsys-generate` | IP catalog and system generation |

The generated files stay in `build/`.
Do not publish the generated files.

## Third-party source in this repository

| Path | Origin | Licence |
| --- | --- | --- |
| `third_party/verilog-ethernet/` | `alexforencich/verilog-ethernet` at `77320a9471d19c7dd383914bc049e02d9f4f1ffb`, four files, unmodified | MIT, see its `COPYING` |

`hardware/ethernet/ip/mac_sources.json` records the SHA-256 value of each file.

## Optional external input

| Input | Variable | Needed by | Licence |
| --- | --- | --- | --- |
| `preload_me.c` from the community `sv_second_pcie_hip` project | `SV_SECOND_PCIE_HIP_SHIM` | Compile with hard IP X202 only (`CATAPULT_PCIE_HIP=x202`) | Its own licence; not included here |

The default hard IP X0 build does not need this input.
The shim changes the fitter's placement check at run time through `LD_PRELOAD`.
It does not change an installed Quartus file.

## Hardware access tools

These tools are needed only for the hardware procedures in [TESTING.md](TESTING.md).

| Tool | Tested version | Use |
| --- | --- | --- |
| `jtag-mpsse-blaster` | 1.0.2 or later | JTAG through the on-card FT232H with Quartus |
| `quartus_pgm` | 25.1std | Volatile SOF load |
| `pciutils` | 3.13 | Read-only link checks |
