# Board inventory firmware

## Goal and safety boundary

The inventory image will give the host a read-only view of independently
qualified board state through the already demonstrated PCIe1 endpoint. It must
leave the USB/JTAG/UART path and its pin assignments alone. The RTL and QSF
do not declare or assign those signals. However, Quartus' default policy for
unused user I/Os is tri-state with weak pull-ups, as confirmed by the generated
Quartus 25.1 `.pin` report. Board and Intel docs indicate the onboard FT232H
uses the Stratix V dedicated JTAG pins; the global unused-user-I/O policy is
therefore not expected to affect JTAG. The exact UART-mode routing, if any, is
not documented. Keep the USB/FT232H and JTAG path out of the design and do not
change the global pin policy to address it. See [PIN_MAP](PIN_MAP.md#ft232h-jtag-and-unused-pin-bias)
for evidence and limits. Board-management
signals are inputs only in the initial image: no I2C start/stop, open-drain
drive, reset, clock-programming, transceiver-enable, flash or EEPROM controls.
The inventory BAR window is made from independent read-only registers. The
host may temporarily set the PCI configuration BAR address and enable memory
decoding, then restore both. It must never issue an MMIO store into the BAR
aperture.

DDR calibration status is safe to expose. DDR memory tests write memory, so the
inventory image must not launch them at configuration or PCIe reset. A future
host command may start a clearly identified destructive qualification only
after the software states that the card's DDR contents will be overwritten.
Runtime application service and bad-page retirement remain later milestones.

## First register-bank contract

The first PCIe image connects eight independent 32-bit input PIOs to BAR2 at
`0x6000 + 0x10 * word_index`, through offset `0x6070`. This spacing follows the
PIO data register's base-address mapping and avoids writing a selector. The
host reader opens `/dev/mem` read-only, checks signature and ABI, keeps bus
mastering disabled, and restores the PCI command and BAR2 configuration
registers. The interface is subject to successful fit/timing and live BAR
validation.

| Word | Candidate content | Source/evidence needed |
| --- | --- | --- |
| 0 | `0x43415049` signature (`CAPI`) | Constant; host checks before remaining reads |
| 1 | ABI version 1 and eight-word count (`0x00010008`) | Constant; host parser check |
| 2 | HIP lane-active, LTSSM, link-up, PERST# and reset-done state | Compare HIP state with host PCI link/config data |
| 3 | 30-bit Gray-coded board-clock count, modulo 2^30 | Synchronized into HIP core-clock domain; host decodes it; wraps every ~8.59 s at nominal 125 MHz |
| 4 | Four management-pad samples in bits 3:0; per-pad-valid in bits 7:4 | Pads sampled previously; bus/device meaning remains unresolved |
| 5 | Zero; DDR unavailable in the first image | Validity bit clear; no EMIF or BIST integrated |
| 6 | Zero; QSFP unavailable in the first image | Validity bit clear; no QSFP controls connected |
| 7 | Validity bitmap for words 0–6 | Bits 0–4 become valid after sampler settling; 5–6 remain invalid |

## Live board-clock counter check — 2026-10-15

**CONFIRMED on this card:** three guarded BAR2 reads of the hybrid inventory
image (`1172:0001`, `0000:02:00.0`) returned ABI `0x00020008`, validity
bitmap `0x0000003f`, and the same PCIe state `0x00005fc0`. The Gray-decoded
30-bit counter samples were 562,060,261, 694,905,866, and 827,531,834. Two
intervals measured 1.063975 s / 132,845,605 cycles (124.858 MHz) and 1.061002 s
/ 132,625,968 cycles (125.001 MHz). This confirms that the counter crosses to
the PCIe read domain coherently and tracks the nominal 125-MHz board clock on
this boot. It is an FPGA-internal frequency observation, not an independent
oscillator calibration.

Each reader invocation reported cleanup success. PCI command was `0x0000`
before and after; BAR2 was restored to `0xfa000000`; bus mastering remained
off. The endpoint was unbound at Gen1 x1, and the host's RAID volume remained
mounted. Inventory validity bit 5 was set (DDR status available); bit 6 was
clear (QSFP status unavailable). The raw DDR word was `0xc30f7c5b`; its
application-facing interpretation is not expanded here beyond the source-level
field definitions. No BAR MMIO store, DMA, JTAG, I2C transaction, or persistent
write occurred.

Word 2 bit allocation: bit 6 reset delay complete; bit 7 sampled PERST# high;
bit 8 HIP link-up; bits 13:9 HIP LTSSM state; bits 17:14 HIP lane-active
vector. Other bits are reserved and read zero. Word 4 bits 3:0 are the sampled
pad levels (IDT SCL, IDT SDA, monitor SCL, monitor SDA); bits 7:4 indicate that
the respective synchronizers have settled. Their bus identities and electrical
meaning are not inferred from these labels.

Unknown or unconnected sources must read as zero with a corresponding validity
bit clear; zero must never imply a measured low level. Every field needs an
evidence label and source note in the card dossier. Avoid bus scans: only known
addresses on confirmed buses may be read, and a device read belongs in a later
explicitly reviewed extension after passive pin validation.

## Integration order

1. Build and statically review the PCIe1 BAR endpoint and host reader. LED0 is
   the HIP link-up indicator in this image.
2. Add only passive inputs whose pin assignment is already supported by the
   reconciled map. Do not constrain or drive USB, UART, I2C, QSFP TX, flash,
   EEPROM, regulator or reset-control pins.
3. Add clock counters and PCIe status first. Validate BAR reads and compare
   against Linux PCI configuration/link data.
4. Integrate the known DDR EMIF and expose calibration/ECC state, with the
   existing BIST disabled and its Avalon request inputs tied inactive.
5. Add safe management-device reads individually after electrical identity,
   bus routing and transaction behavior are established.
6. Run static timing and pin/I/O review, simulate host register access, inspect
   generated pin and fit reports, then document the precise volatile image and
   host read commands before any live load.

Build and test targets must remain non-programming. A hardware load must be a
separate, explicit operation and must preserve a known-good recovery image.

Build with `make pcie-inventory-build`. After a separate volatile load, read
with `make pcie-inventory-read BDF=...`. It performs no BAR MMIO stores, JTAG,
UART, I2C signaling or DMA operation. It does temporarily update PCI config
BAR2/memory-decode fields and restores their original values; bus mastering
remains disabled throughout.
