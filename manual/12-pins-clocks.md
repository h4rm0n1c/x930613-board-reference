# Pins, clocks, and indicators

Use the maintained constraints for a specific design.
Do not synthesize an active output from an unresolved spreadsheet label.
The pin register records source conflicts and the distinction between recovered and measured routes.

| Function | Package pin or nominal source |
| --- | --- |
| Board clock | M23, nominal 125 MHz |
| QSFP reference | T7 / T6, nominal 644.53125 MHz |
| LED 0 | A11 |
| LEDs 7 through 0 | A8, B8, C8, C9, C10, B10, A10, A11 |
| DDR calibration resistor input | B34 |

CONFIRMED on this card: reviewed LED designs produced visible indicator changes.
Use distinct LED positions for diagnostic states.
Do not require a person to distinguish similar blink rates.
The original LED tests and the maintained pin register retain polarity details.

The nominal clock values are design inputs.
Their absolute accuracy was not independently calibrated.
CONFIRMED on this card: all 24 programmable-clock registers were read on N7/P7 at address `0x6e`.
The saved bytes are:

```text
33 33 33 33 90 90 90 90
00 00 00 00 04 04 04 04
40 01 20 00 1f 1f 1f 1f
```

INFERRED from the documented family map: all four selectable presets equal nominal 644.53125 MHz.
They are presets of one differential output, not four independent outputs.
Each preset has P=1, MINT=25, MFRAC=204800 and N=4.
Register 18 is `0x20`; PLL enabled, software selection zero.
FSEL and output-enable routing remain UNKNOWN.
Equal presets make FSEL level immaterial to the decoded frequency in this snapshot.
Clock programming was unnecessary for the measured link tests.

The older DDR README leaves A6 blank and duplicates B29 and A28 across DQ assignments.
The later reference assigns A6 to N25 and uses different byte/bit ordering.
Keep our working constraints; do not copy the older snippet over them.
The reference author's [shared-pinout statement](https://github.com/j-marjanovic/pp-sp-reference-design/issues/7#issuecomment-2378456014) is COMMUNITY-CONFIRMED.
Historical PCIe names also changed; compare physical pins.
AF39 is now PCIe2 RX5 negative, despite its PCIe1 name in an older correction.

A finite input-only observer sampled 565 user pads using its own post-configuration BSDL.
The native SAMPLE/PRELOAD chain has 2,775 bits for that reviewed image.
No EXTEST was used.
Digital samples do not establish analog voltage, continuity or permission to drive a pad.
Factory or baseline unused-pin cells are not interchangeable with that observer's input cells.
Evidence: [October 26 evidence register](../evidence/2026-10-26/findings.json).

Keep unused user pins in the reviewed weak-pull-up input state.
Do not add a global drive override.
Dedicated JTAG pins are distinct from unused user I/O.
The generated pin report is the final check for each image.

Keep reset release local to each clock domain.
An unavailable subsystem must report unavailable and hold its outputs safe.
It must not falsely assert whole-card READY.
The second PCIe HIP remains omitted in the selected design.

The reference DDR map contains 127 memory signal assignments plus the calibration resistor input.
The [complete recovered DDR pin CSV](../evidence/reference-ddr-pinmap.csv) contains all 128 validated assignments.
Its [source record](../evidence/reference-ddr-pinmap-source.json) identifies the exact input and output hashes.
These are recovered assignments, not independent electrical traces.
The owning extraction and verification scripts are included in the snapshot.


## Optional pad functions

Seven pads that measured low have optional functions in the vendor F1517 package table.

| Pad | Optional function |
| --- | --- |
| AR34 | RZQ_0 |
| AK6 | RZQ_1 |
| J6 | RZQ_4 |
| AN34 | CLKUSR |
| AP34 | DEV_OE |
| AM34 | DEV_CLRn |
| AN30 | PR_REQUEST |

These are vendor capabilities, not measured board connections.
Their observed levels fit vendor guidance for unused pads.
The actual ground or resistor connections remain UNKNOWN.
Keep these pads input-only.
Evidence: [current pin register](../docs/PIN_MAP.md).

Evidence: [pin register](../docs/PIN_MAP.md), [board constraints](../hardware/board_inventory/project/pcie1_inventory.qsf), and [platform constraints](../hardware/platform/constraints/platform.sdc).
