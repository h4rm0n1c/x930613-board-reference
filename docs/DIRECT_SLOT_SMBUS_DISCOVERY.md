# Direct-slot SMBus discovery

2026-10-22. The user moved the installed X930613-001 from the USB-cable mining
riser into the full motherboard slot, with all contacts connected.

## FPGA-master follow-up

**CONFIRMED, same boot:** the [reviewed FPGA trial](DIRECT_SLOT_FPGA_MANAGEMENT.md)
reaches0x41,0x4c,0x51 and0x6a on AW26/AV26 after replacing the factory
image. All28 address-only slots complete with STOP; all four buses idle high.
The exact application image restores READY at Gen1x8; the later corrected
FPGA sensor trial also completes all8 reads. RAID and the original at24 binding
remain intact. Per-trial startup page counts are recorded in that report.
This supersedes the FPGA-access prerequisite below; that section records
the preceding host-only experiment.

## Result on our card

**CONFIRMED:** Linux's Intel I801 SMBus adapter reaches this card's management
devices. The EEPROM returns a checksum-valid IPMI FRU identifying Microsoft,
SPFPGA, X930613-001, version2.0. Both known FPGA monitor input cells now read
high in eight passive boundary samples. They previously read low on the riser.

| Address | Physical observation | Interpretation |
| --- | --- | --- |
| 0x4c | Manufacturer0x55, device0x12; config0x00, conversion-rate0x08 | TMP411 identity matches the visually identified U5. Two samples report local32.5°C and remote39.625°C. Remote sensing location and diode-fault validity remain unqualified. |
| 0x41 | Config0x399f, shunt0x0065, bus0x5f3a, calibration0x0000 | Registers match the visually identified INA219 candidate. Bus12.188V, shunt1.01mV, overflow clear. Shunt resistance/rail coverage unknown; no amperes or watts claimed. |
| 0x6a | Indexed block-read count5; bytes ff00000006 | Revision/vendor0 and device ID0x06 match PI6CEQ20200/U9. Register0 retains pin control, PLL enabled and high-bandwidth selection. No configuration changed. |
| 0x77 | Current-address read ACK, byte0x00 | Consistent with the published factory FPGA slave. No register identity or bypass control was changed. |
| 0x51 | Read-only stream contains the matching Storey Peak FRU | Confirms this host bus reaches the installed card; kernel initially labels this client SPD. |
| 0x50 /0x6e | Receive-byte transactions return ENXIO | No response on this host segment. This does not contradict the separate measured QSFP/clock FPGA buses. |

Host adapter: `/dev/i2c-0`, `SMBus I801 adapter at f000`, physical parent
`0000:00:1f.3`. Function mask `0x1fff8008`. Adapter number is this boot's
assignment, not a permanent interface. `i2c-dev` was loaded at runtime; the
I801 driver was already active. No persistent module/driver configuration changed.

The full slot also enumerates the power-on factory PCIe endpoint1414:b100
at Gen2x8. Command0, no bound FPGA driver, no DMA. RAID remains on `aacraid`
and the host's RAID volume remains mounted from `/dev/sda1`.

## EEPROM read without an address-width assumption

The [2026-10-25 offline identity decode](CARD_FRU_IDENTITY.md) now labels all
seven standard product fields and both custom fields. It preserves exact bytes
and trailing spaces, verifies both checksums and records the absent Board Info
area. No new EEPROM access or alignment claim was needed.

Linux automatically instantiated0x51 as a256-byte, read-only SPD client under
`at24`. Reading16 bytes through that interface returned allFF. Its automatic
name is not electronic SPD identification and does not establish address width.

An eight-bit-address SPD and sixteen-bit-address FRU cannot safely be probed
with the same two-byte pointer-setting sequence: it could be a data write to
the former. Instead, the experiment temporarily unbound only `0-0051`, used
ordinary `I2C_SLAVE` ownership without force, and received16,384 single bytes
from its current address. Every transaction was address+READ, one byte,
NACK, STOP. No EEPROM pointer or data byte was transmitted. The original
`at24` binding was restored in a finally path and verified afterward.

The five-second stream contains256 nonFF bytes. A saved-only decoder finds
one valid common header at stream index13295: `01000000010000fe`. Its product
area is80 bytes at relative offset8; both checksums pass. Fields include:
Microsoft, SPFPGA, X930613-001,2.0 and the board serial/asset fields. Raw capture
and complete decoded values are preserved privately in the evidence archive.

Raw stream SHA256:
`70eac5e41af6d5faa8fba294c56abcc8de14bcb91f4fb03684e35b73d7a20cfe`.

### Alignment reconstruction

**INFERRED, strongly:** the unique checksum-valid FRU common header occurs at
raw-stream offset13295 (`0x33ef`). Its header points to a product area at
relative offset8, whose80-byte checksum also passes. The product data identifies
this card. If the U16 marking identifies the community-matched M24128-BW
128-Kbit/16-KiB part, and the standard FRU image begins at EEPROM offset0, then
the capture began at internal address `0x0c11` (`0x4000 - 0x33ef`). Rotating the
raw stream left by13295 bytes produces the archived aligned derivative,
SHA256 `2d346c06fe3974ebd3ed7f0cfca63d98f1f29a8245659da501b3d8580d94a9a2`.

The derived image has the FRU common header at0, product area at8, and valid
checksums. The product area ends at87; offsets88..255 are zero-filled, and
256..16383 are `0xff`. No second FRU header or other non-blank region appears
in the captured revolution. This makes offset0 the clear best-supported FRU
placement and `0x0c11` the best-supported initial pointer. The capture itself
does not independently prove EEPROM capacity or absolute starting address;
those follow from the part-family and standard-FRU-layout assumptions above.
The raw stream remains primary evidence. No EEPROM byte was programmed, even
while Linux's client was unbound.

## FPGA-side passive observation

The October26 offline follow-up (not published) now matches this
USERCODE to saved image0 and replays the dedicated MSEL samples as10010.
The original log is unchanged; no new hardware read was needed.

The previously reviewed fixed SAMPLE script was reused: one known cable and
FPGA, IDCODE/USERCODE read, eight2775-bit SAMPLE/PRELOAD captures, then IDCODE
restore, unlock and close. No EXTEST, configuration, reset, source write or
new bitstream. IDCODE029070DD; live power-on USERCODE0BF39681.

Previously qualified BSDL input cells2511/AW26 and2520/AV26 read11111111.
Clock-bus cells1350/N7 and1353/P7 also read11111111. Before applying the bit
ordering, the decoder reproduced all238 entries in the saved baseline sample
decode with zero mismatches. The saved postconfiguration BSDL identifies fixed
cell positions; this does not associate the current factory design with the
baseline's source revision or claim an exact factory pin-direction netlist.

## What this closes and what follows

**Confirmed on our card:** host SMBus and FPGA-master transactions both reach
the relevant devices on AW26/AV26. Host access reads the exact card FRU and
sensor/clock-buffer registers; the finite FPGA observer also completed reads to
0x41,0x4c,0x51 and0x6a. All four management pairs were high after the direct-slot
move. U74's detailed PCB net map and JP1 pinout are not needed to use these
verified routes.

The user confirmed the mining riser connected PCIe lane 0 and power but omitted
the SMBus contacts. That explains why the card's management devices were absent
through the riser. In the full x16 motherboard slot, after reboot, x1 PCIe and
system SMBus access were present together. We did not measure pull-up voltage
or prove U74 enable state; those details are not needed to explain the riser's
missing management path.
### x1 deployment and SMBus sideband

The card's PCIe1 HIP operates through the first physical lane, and after the
card was installed in the host x16 slot and rebooted, its management devices
appeared on system SMBus. **CONFIRMED together on this host:** x1 PCIe operation
and SMBus sideband access coexist in the x16 slot. PCIe link width does not
determine SMBus continuity. The relevant FPGA pins are AW26 (SCL) and AV26 (SDA). For x1 use,
the slot or adapter must preserve the SMBus sideband contacts, and SCL/SDA must
have appropriate pull-ups. A mining riser that carries
only PCIe lane data and power will not provide that host-management path. In a
self-contained host/card setup, establish sideband continuity and bias as well
as the x1 data lane. The mining riser omitted SMBus, which explains why its
x1 PCIe connection did not expose the card's host-management devices. The x16
slot used here carries both the x1 data path and SMBus sideband. Other x1
adapters must preserve the same sideband path and appropriate pull-ups.

For a compact application, the host can own slow monitoring and FRU reads over
PCIe SMBus, while the FPGA spends logic on PCIe, DDR and QSFP data paths. Keep
host/FPGA access to the shared AW26/AV26 segment coordinated so only one master
owns it at a time. The FPGA reader is already a working fallback and test path.
U38's R416 scale is now known; sensed-rail coverage remains to be established.
U5 remote-diode location/fault validity and the kernel's automatic FRU `at24`
binding still need application policy.

## Evidence and validation

Local capture: `build/direct-slot-smbus-20261022/`.
Durable archive:
`<corpus>/docs/direct-slot-smbus-20261022/`.
Standard-library ioctl scripts preserve each transaction/result. Device
register pointers were selected only for documented reads; no sensor/clock
configuration, calibration or alarm-clear reads occurred. The FRU stream sends
no pointer/data at all. The sole JTAG operation is passive sampling.

Final checks confirm factory identity, command0, unbound FPGA, restored `at24`,
RAID driver/mount and successful JTAG cleanup. Saved FRU decode and BSDL ordering
checks pass. No production RTL/build-flow changed; simulations, `make check`,
Quartus builds and volatile programming were skipped. The prior full portable
suite remains recorded separately. Restricted Quartus MCP reports disconnected;
the existing local Quartus tool performs only the reviewed passive read.
