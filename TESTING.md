# Testing

This page gives the host checks and the hardware procedures.
The host checks need no card.
The hardware procedures change FPGA state and need a separate review.

## Host checks

```sh
make check
```

| Target | Content | Tools | Approximate time |
| --- | --- | --- | --- |
| `make docs-check` | Links, writing limits, licences, restricted files and local paths | Python | Seconds |
| `make test` | Python tests of host readers, register decoders and the Qsys generator | Python | Seconds |
| `make sim` | Platform control, events, clock crossing, allocation, retirement and DMA host pipeline | Icarus, Verilator | About 10 minutes on 16 cores |

Run one simulation with its own target, for example `make sim-platform-control`.
Icarus and Verilator results are separate results.
A skipped simulator is not a pass.
`SIM_JOBS` sets the number of Verilator build jobs.

The release results of these checks are in [VALIDATION.md](VALIDATION.md).

## Build checks

`make led-build` and `make platform-build` compile images and print timing results.
See [BUILD.md](BUILD.md).
A successful compile does not make an image safe to load.
Review each image with the candidate checklist in [chapter 14](manual/14-validation.md) first.

## Hardware procedures

No `make` target loads the card.
Do these procedures by hand, one at a time.
Read [chapter 02](manual/02-safety.md) and [HARDWARE_REQUIREMENTS.md](HARDWARE_REQUIREMENTS.md) first.

| Procedure | Reference | Tools | Changes card state |
| --- | --- | --- | --- |
| Identify the card and JTAG chain | [Chapter 01](manual/01-card.md), [chapter 04](manual/04-programming.md) | `jtagconfig` | No |
| Volatile load of a reviewed SOF | [Chapter 04](manual/04-programming.md) | `quartus_pgm` | Yes, FPGA SRAM only |
| PCIe link and BAR check | [Chapter 05](manual/05-pcie.md) | `scripts/read-platform-pcie.py`, `lspci` | No, after the BAR check passes |
| Platform control and events | [Control ABI](docs/CONTROL_ABI.md) | `scripts/read-platform-control.py`, lab driver | Reads can acknowledge status; read the ABI first |
| DDR qualification and bad-page map | [Chapters 07 and 08](manual/07-memory.md) | `scripts/read-platform-bad-page-map.py` | No |
| Temperature | [Chapter 10](manual/10-management.md) | `scripts/temperature-status.py` | No |
| QSFP diagnostics | [Chapter 09](manual/09-network.md) | `scripts/capture-platform-qsfp.py` | Yes, diagnostic traffic |
| Recovery after an endpoint stall | [Chapter 02](manual/02-safety.md), [chapter 04](manual/04-programming.md) | Root-port link control | Yes |

For each hardware test, record these items:

1. The SOF hash and the source revision.
2. The host, slot, BIOS link setting and kernel.
3. The command, its full output and the time.
4. The recovery image and the recovery result.

Never write configuration flash or EEPROM in these procedures.
Never poll with a tool that changes card state.
