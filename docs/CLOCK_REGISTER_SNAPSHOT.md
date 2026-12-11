# Clock configuration snapshot — 2026-10-21

**CONFIRMED on our card:** all24 reads at address `0x6e` succeed on N7 SCL /
P7 SDA, covering pointer addresses0–23. Each read has a successful status,
controller final NACK and STOP. Two captures of each completed report agree.
Eight subsequent samples show clock high/high and untouched monitor low/low.
This extends the [first-byte result](CLOCK_MANAGEMENT_READ.md).

Register numbers below are decimal; byte values are hexadecimal:

```text
00–07: 33 33 33 33 90 90 90 90
08–15: 00 00 00 00 04 04 04 04
16–23: 40 01 20 00 1f 1f 1f 1f
```

## What the settings mean

**INFERRED using the documented XO-family map:** all four presets have the
same configuration. The clock has one differential output and four selectable
presets; this dump does not describe four independent outputs.

| Field | Each preset |
| --- | --- |
| Predivider P |1 |
| Integer feedback MINT |25 |
| Fractional code MFRAC |204800 (`0x32000`) |
| Output divider N |4 |
| Fractional modulator |Enabled |

Register18 (address `0x12`)=`0x20`: PLL enabled, ADC disabled, software frequency-select0.
The guide combines software selection with physical FSEL pins by bitwise OR.
Their levels remain UNKNOWN, but **all four presets are identical**, so their
levels do not change the configured frequency for this snapshot. Output-enable
routing and actual output state are not encoded in this report.

Assuming the family's nominal100-MHz internal crystal, the guide's equation
with its half-LSB term yields VCO2578.125191MHz and output644.531297684MHz.
This is about47.684Hz /0.074ppm above nominal644.53125MHz. It agrees closely
with the QSFP-reference setting in our working transceiver designs. The
alternative documented114.285-MHz crystal would require VCO2946.410374MHz,
outside the documented1950–2600MHz range. Thus100MHz is the supported inference,
not a calibrated crystal measurement or unique chip identification. No new
physical trace from the oscillator to an FPGA reference pin was measured here.

[Renesas programming guide](https://www.renesas.com/en/document/mat/femtoclock-ng-ceramic-5x7-module-programming-guide),
equation1 and tables4–7, specifies the field coding. Reserved registers16/17/19
are retained as raw data only; their read values are undefined. Do not treat
this dump as a programming recipe. No clock setting needs to change for bring-up.

The [reference author’s earlier report](https://github.com/j-marjanovic/pp-sp-reference-design/issues/3#issuecomment-827792650)
recalls four644.53-MHz presets on a different board (**COMMUNITY-CONFIRMED**).
Our capture now independently supports that configuration on our card. The
unchanged archived driver agrees with the observed P=1 field packing; its
frequency-changing functions were not run. Neither source proves FSEL wiring.

## Reproducible, finite observer

The [reader](../hardware/pcie_x1_bringup/rtl/idt8n4q001_read.sv) adds a compile-time
pointer parameter with unchanged default0. The
[temporary observer](../hardware/management_probe/rtl/clock_snapshot_observer.sv)
serializes24 single-byte reads at nominal100kHz. It transmits only DC,pointer,
repeated START,DD, then receives one byte and sends NACK/STOP. It has no
parameter-data write, retry or host control path. Three read-only288-bit
reports (`CLK0`–`CLK2`) retain every register's status separately. No firmware
CPU is required. The duplicated readers are a bounded discovery implementation,
not an application-platform resource requirement.

All563 other observed pads retain their input direction and inherited pulls.
Only N7/P7 use open-drain low/release; LED0 is the sole ordinary push-pull output.
No monitor transaction, unknown-pin drive, clock reconfiguration, USB/UART
change, flash or EEPROM write occurs.

The fresh eight-worker Quartus compile passes in181.56s, using3037/172600ALMs,
4222 registers, no RAM/DSP/PLL/transceivers. All565 pad direction/bank/pull
checks pass; functional netlist independently shows exactly two open-drain
buffers. All32 timing summaries are positive, minimum+0.018ns. Async pad/LED
paths are excluded; this is finite lab eligibility, not production I2C signoff.
Two reviewed warnings concern retained unread passive registers and JTAG
primitive connectivity. Candidate SOF SHA256:
`5f44e49dddc63624e08bb2c3f8687d69b953f05cd364f58bd6d60da651ea39fe`;
assembler/live USERCODE `02B8F5DA`.

## Validation and next target

Paired Icarus/Verilator tests pass all24 ordered pointers and distinct returned
bytes, a pointer NACK at7 followed by continued reads, and24 bounded preflight
timeouts with a stuck-low SCL. Four host tests check the guide's625-MHz example,
shared P/MINT coding, even-divider coding, bypass, undefined divider and malformed
or failed captures. The saved-data decoder (internal record, not published)
requires six matching completed reports and rejects any unsuccessful read.
Ordinary `make check` includes both tests and cannot program hardware.
Full portable job `fpga-mcp-job-p03logt8` passes, exit0,609.62s.

**CONFIRMED:** exact ABI07 is restored READY at Gen1x1, with fresh allocation0,
PCI command0 and root policy `auto`. This startup scan excludes2 pages /
1048574 usable; scan counts vary. Adaptec `aacraid` and `<host-storage>` remain
intact. Saved kernel delta shows expected FPGA enumeration/resource assignment,
with no new RAID error. The observer is no longer loaded. No reboot was needed.

Restoration and portable-check completion are recorded in the
checkpoint (internal record, not published).
The clock configuration discovery is complete at this level. Continue the
external peripheral work order (internal record, not published): monitor/sensor
routing, six unnamed used pads and QSFP sidebands. Physical FSEL/OE wiring and
absolute clock accuracy remain open; they do not justify speculative outputs
or changing a working clock.
