# Tools and source preparation

The working port uses Quartus Prime Standard 25.1std.0 Build 1129.
Do not rebuild the old complete project with an old Quartus installation.
Generate supported IP separately and preserve the recovered board constraints.
Replace unavailable components where necessary.

The measured host tools include Verilator 5.032, Icarus 12.0, GCC 14.2, Make 4.4.1, and Git 2.47.3.
The scripts use Bash, Python standard libraries, Tcl, and installed Quartus tools.

This repository holds the RTL, constraints, generation scripts, host software, tests and engineering documents.
It excludes generated Quartus databases, bitstreams, vendor packages and factory flash data.
[DEPENDENCIES.md](../DEPENDENCIES.md) lists every tool and external input with its version.

COMMUNITY-CONFIRMED: a JTAG-console failure on X930613-001 was fixed in MPSSE version 1.0.2.
The fix removes VID/PID text from the cable port name.
See [the resolved issue](https://github.com/tow3rs/jtag-mpsse-blaster/issues/2).
Check this before attributing JTAG UART failure to physical UART wiring.
This is published tool evidence, not a new test of our installed binary.

The scripts use no absolute paths.
Do not replace a pinned dependency with its latest revision without review.

For image builds, set the Quartus location:

```sh
export QUARTUS_ROOTDIR=/opt/intelFPGA/25.1std/quartus
```

`make check` runs the documentation checks, host tests and simulations.
It needs no Quartus installation and no card.
`make help` lists the other targets.

Use eight Quartus worker threads where the project permits them.
Do not run large eight-lane simulations together or during a large fit.
A previous Verilator process exhausted memory.
Preserve the shared heavy-simulation lock across checkouts.

Evidence: [toolchain](../docs/TOOLCHAIN.md), [source register](../PROVENANCE.md), and [dependency pins](../hardware/ethernet/ip/mac_sources.json).
