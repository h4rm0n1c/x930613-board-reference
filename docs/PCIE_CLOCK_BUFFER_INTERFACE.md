# PCIe clock-buffer interface

2026-10-21 interface recovery; live update2026-10-22.

**CONFIRMED on our card:** [host indexed block read](DIRECT_SLOT_SMBUS_DISCOVERY.md)
at0x6a returns count5, bytes FF00000006: revision/vendor0 and device ID06.
Defined register0 bits retain pin control, enabled PLL and high bandwidth.
[Our FPGA observer](DIRECT_SLOT_FPGA_MANAGEMENT.md) also ACKs0x6a on AW26/AV26.
No clock configuration was changed. The original unresolved-route discussion
below is historical; an FPGA block-read service is still not integrated.

## Candidate and recovered interface

**COMMUNITY-CONFIRMED board claim:** the [Storey Peak BOM](https://github.com/ruurdk/storey-peak/blob/93b77fbe34628c8b00d33e6b389619512732fa04/BOM.md)
labels U9 `PI6CEQ200`, address0x6a. **INFERRED candidate:** PI6CEQ20200.
**CONFIRMED by user visual inspection, 2026-10-22:** U9 is the described
PI6CEQ20200. The user did not report a complete package/temperature suffix.
This closed base-part identification; subsequent live address/route and
register evidence is recorded above. Do not substitute a board trace from this
part's generic pinout.

**Vendor definitions (live subset qualified above):**
[Pericom Rev B datasheet](https://www.diodes.com/datasheet/download/PI6CEQ20200.pdf),
pages2 and6–8:

- This is a two-output PCIe reference-clock buffer, not a data-lane retimer.
- Seven-bit address0x6a means wire bytes D4/D5. An indexed block read returns
  a count byte before its data. The existing single-byte XO reader cannot
  interpret this response unchanged.
- Register0 bit7 chooses pin control when1, software control when0; its
  default is1. Bit1 selects PLL bandwidth; bit0 enables the PLL when1.
  Defined power-on bits give `(value & 0x83) == 0x83`; other bits are reserved.
- Register3 holds read-only revision/vendor nibbles, documented as0/0.
  Register4 is read-only device ID0x06.
- Register5 sets readback length, default6. That length is mutable.
- Active-low output enables on leads4/17 have internal pull-downs.

**INFERRED consequence:** this candidate can operate from hardware defaults;
absence of a Microsoft initializer would not establish a missing startup step.
That does not establish our board's enable levels or clock routing.

## Original evidence plan (route/readback now measured)

Recover U9's bus connection and factory control policy; base-part identity is
now visually confirmed. Search
for its SMBus framing and identifier in board-specific source or management
firmware, alongside U5/U38/U16 work. There is no need to change the working
PCIe clock to learn its state. Do not test the inferred route by driving an
unknown FPGA pair.

If the route is independently established, a bounded read can select offset0,
receive the count, reject zero/oversized/truncated responses, receive at most
six register bytes and end with NACK/STOP. Preserve unexpected identity or
length as a failed candidate match. Do not write register5 to force a length,
clear bit7 to gain control, or assume an ACK alone identifies this part.
This describes a prospective reader boundary, not a reviewed live procedure.

## Evidence and limits

Archive: `<corpus>/docs/pcie-clock-buffer-20261021/`.
It contains the original vendor PDF from Mouser's mirror, original community
BOM, source URLs/revision/hashes, derived text and rendered tables. The primary
vendor PDF URL returned403/timeout in direct retrieval. The mirror succeeds.
Poppler reports a damaged cross-reference table and reconstructs it; key pages7
and8 were also inspected visually. Original notices are retained.

No factory transaction, address route, clock output, sensor reading or new pin
connection has been measured. This is a usable peripheral protocol/identity
lead, distinct from the unfinished bitstream routing decoder (not published).

## User routing observation — 2026-10-22

**CONFIRMED user visual report:** two connections from U9 run toward the
backside FPGA region labelled C. The user also observes A/B/C labels and has
not identified whether they denote ports or component groups. Record C as a
physical landmark; no electrical continuity, direction or signal identity has
been measured.

Two traces alone do not distinguish a differential clock from two single-ended
management signals. Vendor U9 lead pairs are SRCIN2/3, CLK0 7/8, CLK1 14/13,
and SDATA/SCLK10/11. Lead identification would discriminate those hypotheses.
The known QSF PCIe refclk pairs AF6/AF5 and AF34/AF35 are comparison anchors,
not a demonstrated mapping of region C or a measured U9-to-FPGA route.

The user further locates the U9 route near FPGA rows AF–AH, columns5–6.
**INFERRED:** proximity to the known AF6/AF5 PCIe1 reference-clock pair
supports a clock-route interpretation. This approximate visual location does
not identify exact balls or establish continuity. It supplies no new I2C pair.
