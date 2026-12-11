# Composite diagnostic image

> Historical design note: the four-word smoke-test image described below was
> the first composite checkpoint. Its successor now runs full-span DDR startup
> qualification and page retirement; the current build and live result are
> recorded in [STATUS](../VALIDATION.md), [DDR_RELIABILITY](DDR_RELIABILITY.md), and
> [NEXT_STEPS](../LIMITATIONS.md). This document retains the original BAR2/v2
> interface details and should not be read as the current image description.

## Why this exists

Separate PCIe inventory and DDR BIST projects already work as sources, but the
status endpoint could not report the DDR result. This build joins those existing
blocks behind one host-visible eight-word PCIe BAR2 snapshot. It is the first
composite step toward the card-resident diagnostic system; it is not a claim that
every board feature is integrated.

The image uses **one PCIe1 HIP**, configured for the x8 physical group and able
to negotiate a narrower link. It does not instantiate PCIe2 and does not assign
PCIe2 pins or clocks. The unused hard-IP path is therefore absent from the
fabric design and cannot train a second link or request host resources. This is
the selected safe tie-off: no active second controller.

After DDR calibration, the image runs the existing four-word (256-byte)
write/read/compare BIST from [ddr3_bist.sv](../hardware/ddr3_bringup/rtl/ddr3_bist.sv).
This is a bounded startup smoke test, not a memory qualification scan or a
page-health map. Its 512-bit transactions are visible to the host through the
BAR2 snapshot. The status crosses from the DDR AFI clock to the PCIe clock through
two register stages. The result and failure location are retained by the test
engine, but the BAR exposes only the low 17 word-address bits; full failure data
remains available through the established JTAG diagnostic flow.

## BAR2 ABI version 2

The existing eight PIO words remain at offsets `0x6000` through `0x6070`, at
16-byte intervals. Words are read-only in this design. Word 0 remains the
`CAPI` signature. Word 1 is `0x00020008` (ABI version 2, eight words).

| Word | Contents |
| --- | --- |
| 0 | `0x43415049`, `CAPI` |
| 1 | `0x00020008`, ABI v2 / 8 words |
| 2 | PCIe1 LTSSM, active lanes, DLL-active, PERST# and boot-reset status |
| 3 | Gray-coded board-clock counter |
| 4 | Passive IDT/monitor I2C pad samples and sample-valid flags |
| 5 | DDR init/calibration/BIST flags, 4-bit failure code, and low 17 bits of the failing word address |
| 6 | QSFP status; currently zero and invalid |
| 7 | Validity bitmap: bit 0 signature, 1 ABI, 2 PCIe, 3 clock, 4 passive pad sample, 5 DDR result, 6 QSFP |

The DDR valid bit becomes set after calibration failure or a terminal BIST
result. QSFP bit 6 remains clear. No QSFP transmit, reset, low-power, module
select, or I2C output is included. The transceiver remains an independent next
integration step based on the two-cage Native PHY template and Quartus 25.1
40G/100G PHY investigation.

## Build and evidence

Run `make catapult-diag-build`. It reuses the existing PCIe and DDR Qsys
generation scripts in generation-only mode, combines their generated QIPs with
the existing board assignments, and runs a full Quartus 25.1 software compile.
It never loads an SOF and does not write configuration flash, EEPROM, or I2C
devices. Output lives in a unique ignored `build/catapult-diag.*` directory.

The image includes the fitted board's DDR pins and calibration constraints from
the recovered Storey Peak QSF. Those assignments remain recovered reference
evidence, not a new trace measurement on our board. A successful compile does
not establish timing closure, safe operation, correct runtime enumeration, or
that the short startup BIST can qualify all usable memory. Inspect the fit,
timing, unconstrained-path, and pin reports before considering a separate
volatile-load review.

## Sources and remaining work

- **CONFIRMED on our card:** PCIe1 host enumeration and BAR access within the
  tested x1/x8 configuration; DDR EMIF calibration and full-span BIST using the
  existing standalone images.
- **INFERRED integration:** this new composite top joins the same generated PCIe
  endpoint, EMIF, and BIST modules. The Quartus compile and timing report provide
  the first direct integration evidence.
- **UNKNOWN:** composite timing closure and live operation; full-memory startup
  scan scheduling; mapping BIST/ECC events into the bad-page bitmap; runtime ECC
  retirement; QSFP PHY and DAC operation; application DMA to DDR.

An additional upstream source check found LiteX-Boards revision
[`c2abe2465dbe72de385a4c8b453ffb31c2d86bbb`](https://github.com/litex-hub/litex-boards/tree/c2abe2465dbe72de385a4c8b453ffb31c2d86bbb),
whose Storey Peak target explicitly limits itself to a verified bring-up SoC and
does not drive DDR, QSFP, or PCIe2. It is useful platform/pin evidence, not an
all-peripheral firmware core. The existing Quartus reference remains the closest
full-board design; the new composite supplies the missing safe PCIe/DDR join
without depending on its obsolete Nios II/Qsys project.
