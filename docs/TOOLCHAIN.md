# Host toolchain

Development host; measured versions on 2026-09-08:

| Component | Version/path |
| --- | --- |
| Quartus Prime Standard | 25.1std.0 Build 1129, 10/21/2025 |
| Quartus root | `$QUARTUS_ROOTDIR` |
| Verilator | 5.032, Debian 5.032-1+b2 |
| Icarus | 12.0 stable (`iverilog -V`, not `--version`) |
| GCC / G++ | 14.2.0, Debian 14.2.0-19 |
| Make / CMake / Git | 4.4.1 / 3.31.6 / 2.47.3 |
| FTDI D2XX | installed filename `/usr/lib/libftd2xx.so.1.4.35`, historical package 1.4.35 |
| MPSSE source | `<local>/jtag-mpsse-blaster` |
| Source HEAD | `c4ac7853081298bf37a51bc2b623c044a041a9ad` |
| Installed plugin | `$QUARTUS_ROOTDIR/linux64/libjtag_hw_mpsse.so` |

The source HEAD alone does not prove the binary was built from a pristine checkout.
Doctor records library hashes and dependencies; no rebuilding/reinstallation is
performed. The historical installation steps and udev rule are in the original
record §§7–8. The working source is https://github.com/tow3rs/jtag-mpsse-blaster.

**Community JTAG-console correction:** [upstream issue 2](https://github.com/tow3rs/jtag-mpsse-blaster/issues/2)
reports Nios console failure on X930613-001 with Windows/Quartus17.1 despite
successful programming. The maintainer and reporter confirm that version1.0.2
fixes the cable port name by removing VID/PID text. This is published tool
evidence, not a new test of our installed binary. Check this issue before
attributing a JTAG UART console failure to physical UART wiring.
[Source audit and provenance](COMMUNITY_SOURCE_AUDIT.md).

Scripts default `QUARTUS_ROOTDIR` to the path above and prepend its `bin` and
`sopc_builder/bin` to PATH. Qsys is installed in the latter; adding only `bin`
does not expose Qsys in this execution environment.
Override it explicitly to test a different installation. For interactive use:

```sh
export QUARTUS_ROOTDIR=$QUARTUS_ROOTDIR
export PATH="$QUARTUS_ROOTDIR/bin:$QUARTUS_ROOTDIR/sopc_builder/bin:$PATH"
make doctor
```

Doctor checks synthesis/fitting/assembly/timing/programmer/SignalTap executables,
Qsys generation/scripting, real Stratix V part availability, simulators, compilers,
libraries, USB and JTAG. It only checks the programmer executable's presence.
Exit 1 indicates software issues; exit 2 means software checks passed but hardware
detection failed. Read the raw output to distinguish card absence from access or
cable errors. Evidence is stored in `build/doctor.*/doctor.log`.
These are script exit codes; GNU Make reports a failed recipe with its own exit 2.
This host's USB/JTAG and licensed compilation require execution outside the agent
sandbox; see [VALIDATION](../VALIDATION.md). Do not alter a working installation in
response to sandbox-only failures. JTAG detection has a 30-second timeout.

Known historical benign noise:
`setlocale: LC_CTYPE: cannot change locale (en_US.UTF-8)`.
It did not block compilation or JTAG; no locale changes are required here.
Questa is not a dependency. No new package ecosystem is required; scripts use Bash,
Git, standard Unix tools (including `flock`), installed simulators and Quartus.
