# Passive board observation — 2026-10-20

The user asked to maximize safe software-based investigation and supplied five
board photographs kept privately by the author. Physical measurements from the user are
not a prerequisite for continuing independent investigation. This record closes
the first live boundary-scan and broad input-observer milestone; it does not
establish unknown net identities or authorize output-test scans.

## Established on our card

**CONFIRMED:** eight passive samples of the previously loaded image returned
IDCODE `029070DD` and USERCODE `05910482`. The latter matches the preserved
ABI07 assembler's usercode/checksum. This supports the last recorded restore;
USERCODE is not cryptographic image attestation. Post-configuration BSDL was
generated from a separate copy of that preserved fit, rather than applying the
pre-configuration model to the live design.

Monitor AW26/AV26 read low/low, oscillator N7/P7 high/high, PCIe PERST AB28
high, and clock input M23 changed across samples. The native scan script selects
only IDCODE, USERCODE and SAMPLE/PRELOAD. It restores IDCODE, unlocks and closes.
SAMPLE shifts a preload value into update cells; it never selects EXTEST or
another instruction that applies those values to board outputs. Captured input
bits are interpreted from the rightmost bit at cell0. Clock activity and the
known pin observations support that ordering; they are not a full route audit.

The baseline post-configuration model marks the four proposed QSFP management
pins as internal unused cells. Their raw baseline scan positions are therefore
not valid physical-pin evidence. This is why a separate observer was needed.

## Temporary observer and independent load review

[RTL](../hardware/board_inventory/rtl/passive_pad_observer.sv) retains565
sample registers plus a27-bit heartbeat. Its input-only pads comprise560
previously unused general-purpose pads and the four existing monitor/clock
management inputs plus PCIe PERST. M23 is the clock input; A11 is the sole
application output, using the known LED0 route and baseline4mA/slow settings.
Dedicated configuration/JTAG pins are not application outputs.

The pin plan comes from the preserved ABI07 fit and exact-part generic-I/O
model, excluding power, ground, transceiver, dedicated and non-generic pads.
All560 previously unused pads retain their baseline weak pull-ups; the five
existing inputs retain pull-ups Off. No pull-up was added to the stuck monitor
bus. Bank standards follow the known-working fit:2.5V on banks3/4/7, SSTL-135
on bank8. These are fitted configuration facts, not newly measured rail voltages.
This image temporarily removes PCIe, DDR and QSFP services. It has no flash,
EEPROM, I2C, UART or transceiver controller and does not retain application RAM.

**CONFIRMED offline:** Quartus25.1, eight processors, full compile107s,
149/172600ALMs,592 registers, zero RAM/DSP/PLL/transceiver use and567 pins.
All565 selected locations, input directions, bank standards, disabled bus hold,
termination and inherited pull states pass report checks. All565 input cells
exist in the new post-configuration model. Four-corner setup slack is
+6.725/+6.815/+7.195/+7.294ns; hold+0.210/+0.227/+0.079/+0.073ns.
Asynchronous observation inputs and LED output are intentionally excluded from
synchronous interface timing; this is not an application I/O timing contract.
One warning10036 remains: the retained registers have no fabric reader.
`preserve/noprune` retention is confirmed by the565 fitted inputs/592 registers.

SOF SHA256:
`320794144034260ac8f849ce51bf5f32b7633cdea30d6d02e1188c921a85adb8`.
Assembler/live USERCODE: `02573157`.

Earlier offline attempts were not loaded. QSF brace-enclosed bus names were
treated literally, so that build was stopped and corrected to quoted names.
An appended constraint initially lacked a newline after Quartus rewrote the
file; the parser rejected it. Both failures are retained. The final image
matches explicit LED electrical settings and passes the complete review.

## Live result and restoration

**CONFIRMED:**128 complete2775-bit captures expose all565 selected inputs:
546 stay high,17 stay low,2 vary. The selected pads account for72320 digital
observations. M23 changes60 times; the LED output changes twice, consistent
with the running heartbeat. A changing sample alone does not distinguish an
external signal from a floating/noisy input or establish frequency.

| Pads | All128 samples | Meaning and limits |
| --- | --- | --- |
| AB24/AC24 and AA25/AB25 | High/high for both pairs | Candidate QSFP management pairs are digitally high with inherited FPGA weak pull-ups; external pull-ups, power, cage association and SCL/SDA direction remain unproved. |
| AW26/AV26 | Low/low | Persists with PCIe/DDR/QSFP logic absent and monitor pull-ups Off. Active application logic is not required to reproduce the low readings. No diagnosis of short, missing supply, repeater state or voltage follows. |
| N7/P7 | High/high | Existing oscillator-bus observations reproduced without a transaction. |
| AB28 | High | PERST input high during the isolated-root observer trial; not proof of all PCIe reset sequencing. |
| K22/N20 | Variable | Retain as unexplained candidates; do not assign functions from activity alone. |

Other permanently low selected pads are A8,A10,AK6,AM34,AN30,AN34,AP34,AR34,
B8,B10,C8,C9,C10,J6,J22. Several are documented LED pins. The rest stay
unidentified; low against a weak pull-up is not a resistance measurement.
The complete per-pad map and bit strings are preserved, including all high pins.

The PCIe link was already down before this work: root width0/DLL inactive,
endpoint configuration all ones, no bound driver. No BAR was accessed then.
The trial verified the sole-child FPGA topology and no root transactions
pending, positively disabled only root00:03.0's link, removed the stale unbound
endpoint, and held that link isolated throughout observer programming/sampling.
The Adaptec remains on bus01. This is the reviewed initially-link-down procedure,
not a generic way to reset a device with uncertain outstanding DMA ownership.

**CONFIRMED:** observer load/capture and exact ABI07 restoration pass. Restored
Gen1x1, ABI07 READY, allocation result0, PCI command0,3 startup bad pages and
1048573 usable pages. Root link-control0x0040/power policy `auto`, Adaptec
`aacraid` and the host's RAID volume remain intact. The idle link loss's original
cause remains UNKNOWN. No DMA, configuration-flash/EEPROM writes, FTDI setup
changes or output-test scan occurred. Restoration is the known baseline,
not persistent installation of the observer.

## Photographs and next software work

All five originals are hashed and preserved unmodified. They show the RevB
board identifier, Microsoft-marked Stratix V, Hynix memory, flash, both cage
areas, FTDI/header region, oscillator, monitor area and U74/nearby unpopulated
footprint. Photo1 gives the front overview;2 covers front USB/power;3 covers
the rear cage/monitor/U74 region;4 the rear oscillator/edge routing;5 rear RAM.
The pictured board is not assumed to be the installed card. Visibility is not
continuity, and hidden-layer routes/shunt resistance remain unknown.

Continue software-first: correlate the retained pad map with the photos, and design documented bounded read-only probes
for identified devices. The high candidate QSFP pairs now support reviewing
a fixed-address read probe; direction/selection conflicts still need explicit
treatment. Do not turn this observer into an arbitrary pin driver or a bus
write scanner. Monitor low/low fails idle admission, so active transactions on
that bus remain inappropriate. Keep USB/UART paths out of investigation.

The main application's memory lifecycle, CRC/boot-status integration and
recovery work remain cumulative; this observer does not replace those tasks.

## Reproducible evidence

Local experiment: `build/passive-pad-observer-reviewed-txh6v61g/`.
`pad-plan.json`, `check-observer.py`, `load-review.json`, exact project/RTL,
post-model, programmer logs,128 raw scans, `pin-observations.json`, trial and
restoration logs are retained. No ordinary make/check target programs hardware.
The guarded one-off trial is separate from the portable validation path.

Durable external corpus:
`<corpus>/docs/passive-observation-20261020/`.
Its81-file manifest SHA256 is
`38d42f4e593489b42d60a13c7221cc6ee7fa079ea628eaa56828adaa60a827a5`.
Original vendor notices and user-photo provenance remain. Full host validation
`fpga-mcp-job-kpiwkfi2` passes, exit0,534s; it does not establish hardware
behavior. The distinct compile/review and live trial records establish the
bounded physical result above. No new external download was needed.
[Machine-readable checkpoint](checkpoints/2026-10-20-passive-observation.json).
