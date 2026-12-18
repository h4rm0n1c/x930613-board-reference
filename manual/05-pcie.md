# PCIe connection

## Which hard IP reaches the slot

The FPGA has two x8 PCIe hard IP (HIP) blocks.
Only one of them reaches the full x16 slot in our host.

| HIP | Transceiver group | Where our images link |
| --- | --- | --- |
| `HSSIGEN3PCIEHIP_X0_Y12` | AV38 group | Full slot. CONFIRMED on this card. |
| `HSSIGEN3PCIEHIP_X202_Y12` | AV2 group | Full slot at Gen1 x8 in October 2026, then no link. Lane-0 riser. |

Our images before 2026-11-10 used the X202/AV2 block.
In the full slot they trained Gen1 x8 from 22 to 25 October, then stopped linking.
By November the BIOS had the slot set to x8x8 bifurcation.
When that changed, and whether it caused the loss, is unknown.
See [DIRECT_SLOT_FPGA_MANAGEMENT.md](../docs/DIRECT_SLOT_FPGA_MANAGEMENT.md).
Moving to X0/AV38 gave a stable Gen2 x8 link on the first load.
That image also changed six transceiver settings from the Quartus defaults.
See [Transceiver settings](#transceiver-settings).

## Pin groups

Identify the endpoint by package pin, not by older source names.

| Group | RX lane 0 (+/−) | TX lane 0 (+/−) | Reference clock | PERST# |
| --- | --- | --- | --- | --- |
| X0 / AV38 (full slot) | AV38 / AV39 | AU36 / AU37 | AF34 / AF35 | AC28 |
| X202 / AV2 (riser only) | AV2 / AV1 | AU4 / AU3 | AF6 / AF5 | AB28 |

Lanes 1 to 7 step through AT, AP, AM, AH, AF, AD and AB for RX.
TX lanes step through AR, AN, AL, AG, AE, AC and AA.
The X0 rows are 38/39 for RX and 36/37 for TX.
The [move tool](../scripts/pcie-hip-x0.py) holds the complete table.

## Transceiver settings

The card's factory configuration image differs from Quartus defaults in six static settings.
Each one is an ordinary QSF assignment.
These are values that worked on our card, not a vendor specification.
The method is in [PROVENANCE.md](../PROVENANCE.md).

| Assignment | Value | Applies to |
| --- | --- | --- |
| `XCVR_VCCR_VCCT_VOLTAGE` | `1_0V` | RX and TX lanes |
| `XCVR_REFCLK_PIN_TERMINATION` | `DC_COUPLING_EXTERNAL_RESISTOR` | Reference clock |
| `XCVR_RX_LINEAR_EQUALIZER_CONTROL` | `7` | RX lanes |
| `XCVR_RX_EQ_BW_SEL` | `BW_FULL_12P5` | RX lanes |
| `XCVR_TX_PRE_EMP_INV_PRE_TAP` | `ON` | TX lanes |

The supply value counts as two of the six settings, VCCR and VCCT.
Termination, DC gain, signal detect, output swing and other pre-emphasis values equal the defaults.
The board's VCCR/VCCT rail voltage is UNVERIFIED.

The [move tool](../scripts/pcie-hip-x0.py) appends these settings by default (`--xcvr=card`).
`make platform-build` passes `CATAPULT_PCIE_XCVR`, `card` by default; `quartus` keeps the Quartus defaults.

We applied the hard IP move and all six settings together in the 2026-11-10 results.
It is UNKNOWN which setting is necessary.
CONFIRMED on this card, one load: the default-settings X0 image trained Gen2 x2, not x8.
The factory image trained x8 in the same seating minutes earlier.
The cause of the width loss is UNKNOWN; see the [record](../evidence/2026-12-12-default-settings/findings.json).
CONFIRMED on this card, one load on 2026-12-14: the image built with the card settings trained Gen2 x8 in the same seating ([record](../evidence/2026-12-14-card-settings/findings.json)).
This is consistent with the settings restoring the width; it does not show which setting is necessary.

## Card results on 2026-11-10

Each hold sampled the link 240 times over 60 seconds.

| Image | Load | Result |
| --- | --- | --- |
| X0 probe | First action after a power cycle | Gen2 x8, 0 of 240 bad samples |
| X0 probe, independent build | Volatile JTAG load | Gen2 x8 in 240 of 240 samples |
| X0 DDR/DMA platform | Hot JTAG reload over a running image | Gen2 x8, 0 of 240 bad; platform ready |

The platform image passed a two-page DMA round trip at Gen2 x8.
Data went from host to DDR and back without error.
No long transfer soak has been run.
Evidence: [PCIe evidence register](../evidence/2026-11-10-pcie/findings.json).

## Practical notes

Hot reload works on the X0 block.
The link retrains in under a quarter of a second after a new volatile image loads.
No reboot is needed between images.

The endpoint reports Data Link Layer Link Active as 0 on this block.
That bit is optional for endpoints.
Judge the link from the root port and from endpoint speed and width.

Sticky AER flags such as Surprise Down remain after a reload.
Treat them as notes when the link is stable.

The move to X0 exposed reset timing failures.
Each reset release synchroniser needs a false path into both stages.
Check recovery and removal slack in all four operating conditions.
A build script can exit 0 even when timing fails.

A Gen2 x8 build needs eight PCIe reconfiguration-driver interfaces.
The transceiver controller needs ten.
Our generator had left the driver at one; the [corrected generator](../scripts/build-pcie-x1.sh) checks both.
The effect of the old count on earlier unstable links is UNKNOWN.

Drive the hard IP `test_in` input with `0xA8`.
Intel documents this value; bit 5 keeps the link out of compliance mode.
Our images before November 5 used `0x88`.
Community Catapult designs use `0x90`, which sets bits 4:3 against the documented value.
The effect of each value on this card is not isolated.

A 128-bit image moves 16 bytes per DMA beat.
Use a host helper built for the same beat width.

## Gen3

CONFIRMED on this card: the factory image linked at Gen3 x8 in the full slot of our host.
This shows the host, slot and board path support 8 GT/s.
One earlier factory boot linked at Gen2 x8; its cause was not recorded.
A Gen2 slot setting in BIOS caps any image at 5 GT/s; set the slot to Gen3 first.

Gen3 x8 needs a different Quartus component.
In Quartus 25.1 the Avalon-MM hard IP component rejects Gen3 x8.
Use the 256-bit `altera_pcie_256_hip_avmm` component instead.
It needs eleven reconfiguration interfaces and adaptive equalisation.
Its MSI interface is a conduit, so a 128-bit design cannot be rewired by name.
Intel ships a Gen3 x8 reference design, `pcie_de_ep_dma_g3x8.qsys`.

CONFIRMED on this card: our Gen3 probe on hard IP X0 held Gen3 x8 for 240 of 240 samples.
It loaded over JTAG on top of the running factory image, without a reboot.
Root and endpoint reported all three equalisation phases complete.
The probe has one 4-KiB BAR and cannot master the bus.
The probe itself carries no platform service.

### Gen3 platform and register access

CONFIRMED on this card: our platform image on hard IP X0 held Gen3 x8 and reported `ready` over BAR0.
It read the 4-KiB control window in about 0.8 ms.
Host-to-DDR DMA now runs at Gen3 x8 on the card; see [Host data transfer](06-dma.md).

Access BAR0 with single 32-bit loads and stores only at Gen3.
The 256-bit Avalon-MM hard IP completes only one-dword BAR0 reads.
Intel's `altpcieav_dma_rxm.sv` checks the length at line 265 and returns Completer Abort at line 578.
Our simulation reproduces the abort for two-, four- and eight-dword reads.

On the card, a Python slice copy of BAR0 issued wide reads.
The host stalled about 4.5 seconds, then the endpoint stopped answering configuration reads.
The reader then reported that the command register did not keep its value.
That message came from the later restore write, not from the cause.
The same image passed 5 of 5 configuration-only tests and failed 3 of 3 wide copies.

Do not use `memcpy`, `memcpy_fromio` or Python slices on a Gen3 BAR0 mapping.
Use `readl` and `writel`, or a loop of 32-bit loads.
Setting `enable_rxm_burst_hwtcl` moves only BAR2 to a bursting master; BAR0 keeps the one-dword rule.
The 128-bit Gen2 images do not show this limit.

Evidence: [Gen3 platform register](../evidence/2026-11-12-gen3-platform/findings.json), [dword reader](../scripts/read-platform-pcie.py), [BAR0 bench](../tests/gen3_bar0_read_tb.sv).

### Factory Gen3 configuration

Decoded factory bytes show one Gen3 hard IP difference from a default Quartus build.
It is the phase-2 equalisation request table, which lists the presets the endpoint asks the host to try.

| Entry | Preset | More / less pointer | Required BER | BER time (0.5 ms units) |
| --- | --- | --- | --- | --- |
| 1 | P9 | 3 / 3 | 0 | 4 |
| 2 | P7 | 2 / 4 | 0 | 4 |
| 3 | P8 | 5 / 5 | 0 | 4 |
| 4 | P9 | 6 / 6 | 31 | 12 |
| 5 | P7 | 6 / 6 | 31 | 8 |
| 6 | P8 | 6 / 6 | 31 | 4 |

Intel's default table tries P7 and P8 in four entries.
Full swing, low frequency, TX presets and phase controls equal Intel's defaults.

Reproduce the table with documented IP parameters, set by QSF `set_parameter` on the hard IP instance.
Set `hwtcl_override_g3rxcoef` to 1 and give `gen3_coeff_N_*` values for all 24 entries.
With the override on, entries 17 to 24 must carry Intel's internal defaults explicitly.
Leaving them at zero changes nine fields.
The complete 217-line parameter list is in [`hardware/platform/project/gen3_eq_params.txt`](../hardware/platform/project/gen3_eq_params.txt).

A Gen3 build already selects the factory's 1.0 V supply mode, RX common mode and TX pre-tap inversion.
Three transceiver settings still need QSF lines: CTLE 7, full equaliser bandwidth and DC-coupled reference clock.

Keep the hard IP's internal data movers connected to some memory, even when unused.
Left unconnected, Intel's data-mover RTL fails synthesis with error 10232.

It is UNKNOWN whether Intel's default table also trains on this host.
Evidence: [Gen3 register](../evidence/2026-11-11-gen3/findings.json), [November 11 register](../evidence/2026-11-11-knowledge/findings.json).

## Not yet established

x8/x8 bifurcation has not been tested.
Image0 enables both blocks, which suggests a bifurcated mode.
With the BIOS set to x8x8, root function `00:03.2` still did not appear on 2026-11-11.
The root port then reported x8 capability instead of x16.
It is UNKNOWN whether this host's BIOS supports x8/x8 on this slot.

Two x8 blocks cannot form one x16 endpoint.
A non-bifurcated slot supplies only one host link.

Warm reboot with our image in configuration flash is UNVERIFIED.
Consumer-quality removal, power management and fault recovery remain UNVERIFIED.

## Older results

An x8-capable endpoint on the X202 block negotiated Gen2 x1 through a lane-0-only riser.
The riser connects the lane nearest the case rear.

Set the requested generation in both the endpoint and helper IP parameters.
A file name containing Gen2 does not prove the generated rate.
Read the generated configuration and the negotiated link status.

The diagnostic identity is `1172:0001`, class `ff0000`.
Do not treat `b100`, `b101` and `1172:0001` as interchangeable driver contracts.

Keep the upstream root port awake during guarded configuration and BAR access.
Verify responsive configuration space and Linux BAR assignments before MMIO.
CONFIRMED on this card: the ABI 0.7 control driver binds with MSI and a polling watchdog.
One health-event self-test delivered vector-0 MSI with a sequence-checked record.
DMA-completion interrupts and a queued DMA service are not yet established.

In the recorded host, the FPGA is `0000:02:00.0`, below root `0000:00:03.0`.
The RAID controller is a separate function at `0000:01:00.0`.
Recheck topology before applying any host-specific recovery.

On October 25 the link held Gen1 x4 in all 121 samples over 600 seconds.
The user reports that bumping the card during QSFP removal caused the narrowing.
Five-second sampling can miss shorter transitions.

Evidence: [October 26 register](../evidence/2026-10-26/findings.json), [configuration audit](../docs/ENGINEERING_2026-10-17_PCIE_CONFIGURATION_AUDIT.md).
