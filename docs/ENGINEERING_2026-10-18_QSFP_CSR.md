# Reset-held QSFP CSR trial — 2026-10-18

## What the card proved

**CONFIRMED on our card:** both logical PHY services completed their five-word
CSR capture with PCS RX, PCS TX and PMA resets asserted. Each accepted exactly
one SNAP command, advanced sequence from zero to one, and published a coherent
valid snapshot without timeout or command rejection. PCIe remained Gen2 x1;
bus mastering stayed off. DDR allocation ID stayed zero and application-ready
remained asserted. No cage sideband, I2C or PHY write/reset-release command was
issued, and no DAC/module presence or physical cage identity was assumed.

| Logical service | Candidate word offsets | Raw words in order |
| --- | --- | --- |
| 0 | `0x013`–`0x017` | `0x00000000`, `0x00000008`, `0x00000000`, `0x00000000`, `0x0000000e` |
| 1 | `0x013`–`0x017` | `0x00000000`, `0x00000000`, `0x00000000`, `0x00000000`, `0x00000028` |

These values prove responsive access through both logical paths in this exact
reset-held variation. **UNVERIFIED:** the protected decoder's exact register
semantics, logical-to-physical cage/lane mapping, reference clock suitability,
calibration/lock, DAC interoperability, Ethernet framing and traffic. The raw
words are not interpreted as link health, hardware faults, BER or a cage test.
Some candidate reads consume diagnostic bits according to the vendor map;
there was no periodic polling or second capture of either port.

## Image, transport and review

The SOF is the same fitted composite already qualified for the Gen2 DDR suite:
`e394a83f2beeed6e6b5a6b514fa99ea86b8f5b0d39b7912370f89df8327c871e`.
No FPGA compile was needed for this trial. The source added later for temperature
acquisition is not part of this image. Its existing incomplete timing coverage
and raw response-bundle margin restriction remain unchanged; this experiment
is not production timing signoff or QSFP link qualification.

`capture-platform-qsfp.py` uses the existing command/sequence/coherence helper
and the new native `qsfp-mmio32` shim for aligned 32-bit volatile protocol
accesses with CPU/compiler fences. Its only store operation is SNAP at `0x500`
or `0x540`. The supervised endpoint is unbound, exclusively administered,
BME-off, and below the awake sole-child root. PCI identity, assigned BAR0,
header/capability/reset-held status and per-port admission are checked before
capture; binding and config are rechecked before the store. The PCI command is
restored exactly afterwards. The tool defaults to a no-device plan.

Source-only/offline acceptance before the load included eight transport tests,
four existing command-protocol tests and a complete `SIM_JOBS=8 make check`.
Cases include both ports, full-width native access restrictions, timeout and
no retry, an unexpected driver bind before the command, interrupted cleanup,
wrong ABI, default no-device behavior and exact memory-decode restoration.
These fixtures do not emulate a broken host PCIe MMIO transaction. No new live
timeout, link-loss or reset-during-transaction stimulus was injected.

## Final state and reproducibility

**CONFIRMED:** the separately reviewed outer procedure restored the exact
ABI 0.7 recovery SOF after the observations. Gen1 x1, fresh allocation ID zero,
startup READY, three bad pages and 1,048,573 usable pages were verified.
Endpoint command returned to zero, driver stayed unbound, and root policy
returned to `auto`. Adaptec remained bound and the checkpoint filesystem
mounted. The trial exited zero with observations complete and restoration true.
No host reboot, persistent flash or EEPROM operation occurred.

Archive:
`<archive>`.
It preserves both raw JSON captures with before/after state, the native library,
as-run host sources/hashes, exact SOFs, load review, full transcript, per-stage
control/config captures, validation log and final result. The later source and
simulation records for temperature are separate from these as-run host inputs.
See [map/read effects](QSFP_STATUS_MAP.md) and whole-card priorities (not published).
