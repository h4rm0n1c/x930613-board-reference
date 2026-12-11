# QSFP cage identification

2026-10-25.

## Result

**CONFIRMED on our card:** the cage labelled **NIC** uses QSF QSFP0's
management bus. The cage labelled **Switch** uses QSF QSFP1's management bus.
Use the printed labels; no left/right viewing convention is required.

| Printed cage label | QSF management group | SCL | SDA | Address 0x50 with this setup |
| --- | --- | --- | --- | --- |
| NIC | QSFP0 | AB24 | AC24 | ACK; one current-address byte returned |
| Switch | QSFP1 | AA25 | AB25 | Address NACK; cage empty |

The user left the DAC connected to NIC and removed its other end from Switch.
Both buses previously acknowledged with both cable ends installed.
This controlled difference identifies the management groups.
The returned byte is not an explicit-offset module identity.

## Measurement

The unchanged, previously reviewed QSFP observer performed four finite reads:
QSFP0 normal direction, QSFP0 reversed, QSFP1 normal and QSFP1 reversed.
Both stable report reads returned:

```text
51520104A200A200A200E008
```

| Slot | Group and direction | Status | Interpretation |
| --- | --- | --- | --- |
| 0 | QSFP0, QSF direction | E008 | Done, address ACK, STOP feedback complete, no error; byte 08 |
| 1 | QSFP0, reversed | A200 | Done, address NACK, STOP feedback complete |
| 2 | QSFP1, QSF direction | A200 | Done, address NACK, STOP feedback complete |
| 3 | QSFP1, reversed | A200 | Done, address NACK, STOP feedback complete |

The observer sends only a read address and receives one byte per successful
attempt. It sends no pointer, page, configuration or data write. Only the four
known management pins become open-drain outputs. It has no packet transmitter,
DMA engine or QSFP sideband control. The current pointer can advance; the
selected byte can have read side effects. See the original
[observer contract and image review](QSFP_MANAGEMENT_READ.md).

Observer SOF SHA-256:
`be1c693cadab34575bbc2a0642236ede4cb3a0c8efc1708d58162f6eadf7ab15`.
JTAG IDCODE `029070DD` and observer USERCODE `02670DF2` pass the passive check.
All archived review-input hashes match. No RTL change or new compile was needed.

## Evidence and scope

Working record: `build/qsfp-cage-map-20261025-fzh498pn/`.
Durable record:
`<corpus>/docs/qsfp-cage-map-20261025/`.

The result identifies the two management buses by physical cage label.
It does not independently remeasure each serial lane's cage assignment.
The existing QSF associates the same QSFP0/QSFP1 names with serial groups;
direct physical serial-lane correlation remains a separate measurement.
Workbook A/B names, module reset, low-power, select and interrupt routes are
not established by the address response.

The card initially ran ABI 0.7 at Gen1 x8 with the MSI control driver bound.
The finite trial preserved its event log, unloaded that driver, verified DMA
idle and fresh allocator state, then isolated only the sole-child FPGA root.
No flash or EEPROM was written. Recovery results are retained in `result.json`.

## Recovery result

**CONFIRMED:** exact ABI 0.7 restoration reaches READY at Gen1 x8, with
3 bad pages and 1,048,573 usable pages. DMA status is zero before the observer
trial and before restoring MSI. No DMA command was issued.

The original MSI-plus-watchdog driver is bound again; command `0x0406` and
root power policy `auto` match the initial state. BME is enabled for MSI only.
The previous driver event log was saved before unload. All five new startup
events were saved through polling before MSI was restored; the new MSI bind's
IRQ count starts at zero. No interrupt self-test was requested.

Adaptec remains bound to `aacraid`, and `<host-storage>` remains mounted.
Before/after root-port status dumps are identical. Existing sticky AER flags
were not cleared. The captured kernel delta contains enumeration and driver
binding messages, with no new PCIe or RAID error.

Checks: archived review hashes, copied image/support hashes, running-module
build-note comparison, runner syntax, stable duplicate report, passive JTAG
identity capture, restored ABI/allocator/driver/command and host coexistence.
The prior RTL simulation and timing reviews apply to the unchanged image.
No new compile or full simulation suite ran for this physical mapping trial.

## Module presence (2026-11-12)

**CONFIRMED on our card:** read-only SAMPLE scans under our Gen3 platform image
with the DAC's NIC end inserted, then with both ends removed, show no input pad
changing to a new stable level. The only inputs that vary are 34 DDR pads and the
125 MHz clock (M23). NIC-cage ModPrsL does not reach an FPGA user pad; the
Switch-cage result of 2026-10-25 is the same. Evidence:
`<archive>`.
