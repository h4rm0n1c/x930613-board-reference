# Configuration-memory health: internal access — 2026-10-19

**CONFIRMED offline, not on-card:** Quartus25.1 accepts and fits the installed
`stratixv_crcblock` primitive for our selected `5SGSMD5K1F40C1` target. The
isolated probe uses one of one CRC blocks, zero physical I/O pins, and five
virtual ports. Its fitter reports external `CRC_ERROR` pin **Off** and internal
scrubbing **Off**. Both map and fit exit0. No assembler/programmer, error
injection, persistent write or live JTAG operation was used.

This establishes an internal observation route without reserving/driving a
board pin. It does not qualify detection timing, error reporting, correction,
or recovery on the physical Microsoft device. The probe is not an application
image and is never eligible for loading.

The installed primitive exposes `crcerror`, serial `regout` and
`endofedfullchip`, with `clk` and `shiftnld` inputs. The probe uses the default
oscillator divisor256 and no correction options. Original vendor source and
copyright notices are preserved unchanged with the evidence.

The prior combined seed3 fitter report explicitly records CRC error pin Off
and internal scrubbing Off. Our maintained platform has no deliberate CRC
monitor instance or host capability yet. Neither this result nor any vendor host-software
counter establishes the factory image's actual mitigation mode.

## Vendor contract and next implementation boundary

Stratix V supports continuous user-mode checking of configuration RAM. Its
error-information register can be read through the fabric or JTAG; retrieving
coherent detail has a bounded frame interval. Recovery requires a system policy
that chooses a safe reconfiguration point. [Detection process](https://docs.altera.com/r/docs/683665/current/stratix-v-device-handbook-volume-1-device-interfaces-and-integration/error-detection-process).

Internal scrubbing is a separate option that can correct single-bit and
double-adjacent configuration errors. This is distinct from external DDR ECC
and from flash repair. No correction option was enabled in our probe.
[Internal scrubbing](https://docs.altera.com/r/docs/683665/current/stratix-v-device-handbook-volume-1-device-interfaces-and-integration/internal-scrubbing).

Next add a bounded internal monitor and coherent error-detail reader, with
retained first-fault/session evidence and explicit validity/overflow states.
The follow-up below establishes the vendor's67-bit layout and an installed
reader candidate; confirm the generated reader/clock constraints before integration. Qualify its
clock crossing and event publication before a future combined-image fit.
Configuration corruption can affect the observer itself: an apparent clean
status must not justify continued DMA or automatic reset/reload after an
unexplained failure. Recovery must preserve host DMA ownership and unrelated
host devices. External-pin use, scrubbing, deliberate injection and automatic
reconfiguration remain separate, unqualified changes.

## Reproduction and preserved evidence

Probe: `build/stratixv-crc-core-probe-ywe4n4f6/`; all input definitions and
map/fit reports are preserved at:
`<corpus>/docs/configuration-crc-core-20261019/`.
Its `evidence.json` records source paths and consulted URLs;
`manifest.json` hashes19 files, including unmodified installed help/primitive
source, the probe and reports. Manifest SHA256:
`63e1eba2fea85bed8641d2d8487cc649479c274bc5f9237b9869e7c06c120fec`.
Web pages were consulted through search; their full bodies are not archived.
The SearXNG general-web canary was CAPTCHA-blocked and its GitHub specialist
query returned no results; the linked vendor handbook supplies the web evidence.

## Follow-up: existing reader and exact-family format

**CONFIRMED source/offline, physical behavior UNVERIFIED:** Quartus25.1
ships two EMR unloader source trees. The `ip/altera/pgm/` copy uses nonblocking
sequential assignments; the older parallel tree uses blocking assignments in
the same state registers. Both metadata trees select67 bits for Stratix V.
Their introductory30+16-bit comments describe an older layout and must not
override actual family selection. The currently generated platform does not
instantiate either unloader.

The vendor's Stratix V handbook register diagram and the explicit67-bit JAM
example in [AN539](https://docs.altera.com/r/docs/683075/current/an-539-test-methodology-of-error-detection-and-recovery-using-crc-in-intel-fpga-devices/unloading-the-emr-using-an-external-host)
agree on these fields. This is a configuration-frame address, not a DDR page
or application pointer. The JAM example was read, never executed.

| Bits | Field |
| --- | --- |
| 66:35 |32-bit syndrome |
| 34:19 |16-bit frame address |
| 18:9 |10-bit double-word location |
| 8:7 |2-bit byte offset |
| 6:4 |3-bit bit offset |
| 3:0 |Error type:0 none,1 single-bit location,2 adjacent-double location,15 other; retain other values as unknown |

For GS memberD5 the handbook lists an estimated minimum EMR update interval
of3.13us at the fastest checking setting; lower error-detection frequency
increases the interval. Full-device checking is a separate duration:
38ms minimum to19.42s maximum across the documented divisor/frequency
extremes. A clean sample therefore cannot promise immediate detection.
[Update interval](https://docs.altera.com/r/docs/683665/current/stratix-v-device-handbook-volume-1-device-interfaces-and-integration/minimum-emr-update-interval),
[whole-device duration](https://docs.altera.com/r/docs/683665/current/stratix-v-device-handbook-volume-1-device-interfaces-and-integration/crc-calculation-time-for-entire-device).
The isolated primitive probe's divisor256 was not a production latency choice.

`build/emr-unloader-source-probe-75m85oky/` exercises the unchanged installed
`pgm` reader with Intel's actual LPM counter model and an explicit behavioral
CRC serial-register model. Icarus passes all67 walking bits, asymmetric
payloads, automatic/manual read, bounded125-MHz/divisor256 completion,
one-cycle valid publication, reset discard and pending-request overflow
(72 completed reads). No physical error was injected. Verilator is **SKIPPED**
for this probe after rejecting the vendor LPM model's unconnected tristate
`updown`; the failure log is retained, with no production-source workaround.

The reader has no streaming backpressure. Its `emr_valid` is a pulse despite
the introductory comment saying toggle, and `emr_error` is not a retained
first-fault record. A future wrapper must retain the first raw67-bit result,
generation/time, overflow and synchronized detection state independently of
host polling. Invalid/overflowed location data cannot authorize continued DMA
or automatic reload. Review the vendor-generated clock constraint as well as
the serial-reader completion bound before composing another image.

Preserved follow-up: `<corpus>/docs/emr-unloader-followup-20261019/`.
Its13-file manifest SHA256 is
`b96f6503f89c2e1ba5799c171168d96e4b36429ba26be265cab1d86c354f4a6e`.
The downloaded November2011 handbook is historical evidence; its maximum
checking frequency and injection-register width differ from later documentation.
Use the later Stratix V handbook/AN539 for the format and timing above.
