# Known-address I2C discovery

2026-10-22. User-directed cross-bus discovery. Separately reviewed volatile
trial and exact ABI07 restoration complete.

## Experiment

The finite observer tests seven seven-bit addresses on each of four documented
bus pairs. It sends START, address+READ, receives at most one byte, sends NACK
and STOP. It never sends a write address, register pointer or data payload.
There is no retry or bus-clear operation. Current-pointer reads may advance a
device pointer or clear a read-sensitive flag; no application uses these buses
during the isolated trial. An ACK establishes a response, not device identity.

| Bus | SCL/SDA | Inherited weak pulls |
| --- | --- | --- |
| Clock | N7/P7 | Off |
| QSFP0 | AB24/AC24 | On |
| QSFP1 | AA25/AB25 | On |
| Monitor/FRU | AW26/AV26 | Off |

Clock and both QSFP pairs have prior physical read evidence. Monitor routing,
supply and ownership remain unresolved. No new FPGA pad or polarity is guessed.

| Address | Reason to test; identity remains conditional |
| --- | --- |
| 0x41 | Community U38 INA219 address; straps unverified |
| 0x4c | Vendor-fixed U5 TMP411A address |
| 0x50 | QSFP module memory |
| 0x51 | Community/related Microsoft FRU EEPROM address |
| 0x6a | Vendor U9 PCIe clock-buffer address |
| 0x6e | Previously measured clock oscillator |
| 0x77 | Candidate FPGA management-slave address from related designs |

The observer serializes all28 slots at a nominal25kHz, with a10ms deadline per
attempt. A low preflight, lost arbitration, timeout or failed STOP quarantines
that bus for the remaining addresses. Address NACK followed by successful STOP
allows the next address. The original fault remains in its slot; later skips
use error7. This is neither an exhaustive address scan nor enumeration of
devices behind an unknown mux or disabled electrical segment.

## Implementation and verification

- RTL: `hardware/management_probe/rtl/known_i2c_address_observer.sv`, reusing
  `hardware/qsfp_probe/rtl/qsfp_current_address_read.sv`. The reader's new
  compile-time address parameter defaults to the original0x50.
- Compile-only entry: `scripts/build-known-i2c-addresses.sh reviewed-pad-plan.json`.
  No ordinary test or build entry programs hardware.
- Independent target models check actual read-address bytes, one-byte receive,
  controller NACK, STOP, serialization and no repeated traffic. Normal and
  arbitration/stretch/preflight fault cases pass both Icarus and Verilator.
- Saved-only decoder: `scripts/decode-known-i2c-addresses.py`. Three unit tests
  cover address ordering, original faults/skips and malformed/unstable reports.

Reviewed candidate build: `build/known-i2c-addresses.j6379G`.
SOF SHA256: `c1229318b455abc386efb71ff04b8e7485ca0d5bbed97c62a317ded557fdf19c`.
USERCODE: `02A87D33`. Exact part5SGSMD5K1F40C1, Quartus25.1std, eight threads.
2,826 ALMs,4,346 registers, no RAM/DSP/transceiver use. All32 timing summary
slacks are positive; minimum0.021ns. Only vendor JTAG TDI/TMS/TDO ports remain
unconstrained. Asynchronous bus/pad paths are intentionally false-pathed.

Fitter review checks565 pad locations, directions, bank standards and pulls:
557 inputs, eight true physical open-drain buffers at4mA/slow slew, and known
LED0 as the sole push-pull user output. The two synthesis warnings concern
retained passive registers and implicit/unused JTAG primitive ports. Fitter,
assembler and timing stages report no errors or warnings.

Hardware procedure isolates only the FPGA's sole-child root port, checks no
driver/DMA/allocation owner, loads this volatile SOF, validates IDCODE/USERCODE,
reads the488-bit report twice, then restores exact ABI07 in a finally path.
No boundary-scan output test or In-System Source write is used. RAID binding
and mount, restored readiness, PCI command and root power policy are checked.

## Saved report format

The fixed In-System Probe instance `I2CR` has488 bits:32-bit header
`0x4932011c` (magic, version1, completed28), eight final digital line levels,
then28 result words. Result0 occupies the least significant16 bits. Slots0–6
belong to the clock bus,7–13 to QSFP0,14–20 to QSFP1 and21–27 to monitor.
Within each bus the address order is the table above. The line byte packs
SCL then SDA from least significant bit, in the same bus order.

Each result packs done15, address-ACK14, STOP-confirmed13, busy12,
error11:8 and received-byte7:0. `e0xx` is a successful single-byte read;
`a200` is address NACK followed by STOP. `8100` means preflight low and no
transaction; `8700` means skipped because an earlier attempt quarantined the
bus. Other errors retain deadline, arbitration-loss, failed-STOP or invalid-state
evidence. Two identical complete reports are required before decoding.

## Live results

**CONFIRMED on our card:** the488-bit report and repeat match exactly, with
header `4932011c` and line byte `3f`. All28 slots complete: three successful
reads,18 address NACKs with STOP, one low preflight and six quarantined skips.

| Pair | ACKed address; current-pointer byte | Other observations |
| --- | --- | --- |
| N7/P7 | 0x6e;0x1f | Other six addresses NACK; final high/high |
| AB24/AC24 | 0x50;0x08 | Other six addresses NACK; final high/high |
| AA25/AB25 | 0x50;0x08 | Other six addresses NACK; final high/high |
| AW26/AV26 | None attempted | First slot records low preflight; six later slots skipped; final low/low |

IDCODE `029070DD`, USERCODE `02A87D33` and the sole488-bit `I2CR` instance
match the reviewed candidate. Current-pointer bytes do not identify a register
or device. This pass found no additional responding device at the seven tested
addresses. It does not establish absence of a device requiring another read
protocol, a different strapped address or an inaccessible bus segment.

The working-clock-bus hypothesis is now tested at these addresses: U5's fixed
0x4c and candidate U38/U16/U9 addresses0x41/0x51/0x6a NACK there and on both
QSFP pairs. The monitor segment remains the direct blocker. Next useful work
must resolve its electrical ownership/supply/route or obtain another
independently corroborated pair; repeating the same transaction cannot resolve
a preflight low. U74 is a translator, not an addressable I2C slave.

Trial and exact restoration results: `build/known-i2c-addresses.j6379G/`.
Durable archive:
`<corpus>/docs/known-i2c-addresses-20261022/`.

**CONFIRMED restoration:** exact ABI07 SHA256
`8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477`
returns READY with memory enabled at Gen1x1, command0 and allocation result0.
Startup marks3 bad pages and1,048,573 usable pages. RAID remains bound to
`aacraid`, the host's RAID volume remains `/dev/sda1`, and root power policy returns
to `auto`. The initial root link was already inactive with unresponsive stale
endpoint configuration; the trial used the previously reviewed inactive-link
containment path and did not attempt a preflight BAR read. Restoration produced
an active x1 link. This is not a qualification of the separate idle-link-loss
problem. No DMA, flash/EEPROM programming or persistent firmware change occurred.

## Validation record

Focused composed simulations pass in Icarus and Verilator for both normal and
fault cases. Fourteen additional Icarus cases cover ACK/NACK at each address.
The three saved-report decoder tests pass. Source hashes, fitted electrical
settings, physical open-drain buffers, timing summaries and report identity pass
the separate image review. The live trial and restoration return exit0.

The first `make check` run failed with `Bad substitution`/`source: not found`
after the test-list file was edited while Bash was reading it. The saved
invocation already specifies Bash; no temperature RTL defect was established.
A fresh `make check` run with the unchanged runner passes, exit0:
`build/known-i2c-addresses-20261022/make-check-rerun.log`. It includes the seven
original core fault modes, old QSFP composition and both new28-slot scenarios
in Icarus and Verilator. `git diff --check` also passes. No ordinary validation
step programs hardware. Six monitor slots are intentionally skipped in the
separate live trial, as recorded above.
