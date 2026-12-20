# U5 monitor-path test — 2026-10-21

**Direct-slot follow-up,2026-10-22:** [FPGA temperature reads now work](DIRECT_SLOT_FPGA_MANAGEMENT.md).
Host access identified TMP41155/12. The old FPGA pointer reader received55 then
12 with its final-NACK-low flag and stopped before temperatures. A target model
with40ns delayed data release reproduced the failure. Adding a complete low
phase before the final NACK passes both simulators, a fresh fitted review and
all8 live reads: manufacturer55/device12, config00/rate08, local31.5°C and
remote33.3125°C. Remote diode route/fault status remains unqualified. Pads are
high in all8 subsequent passive samples. This supersedes the old low-line
blocker; that report below describes the earlier riser setup. No persistent write.

**CONFIRMED on our card in the earlier riser setup:** AW26/AV26 remain digitally low with fitted weak
pull-ups On in a reviewed volatile observer. The probe aborts at bus preflight,
before START or any address/pointer transmission. No U5 identity or temperature
was read. Exact ABI07 is restored READY; Adaptec and RAID remain intact.
This is a failed device-access prerequisite, not a temperature-sensor failure.

## Source evidence and the bounded change

**COMMUNITY-CONFIRMED:** the recovered Storey Peak FPGA-I/O workbook maps
AW26 to U5:8/SCL and AV26 to U5:7/SDA. Sheet1 C6 recommends weak pull-ups for
standalone operation. The reference QSF independently assigns the same pair,
2.5-V I/O and explicit weak pull-ups On. The workbook BOM names TMP411A and
M24128-BW for U5/U16. These are recovered claims, not measured continuity or
fitted-device identification on our installed card.

- [Workbook](https://github.com/taylor891229/catapult-v2-StoreyPeak-RE/blob/0efd9c53f54791a837aa0937812b7de499ca676b/docs/fpga_io.xlsx),
  revision `0efd9c53f54791a837aa0937812b7de499ca676b`, sheets1/2.
- [Reference QSF](https://github.com/j-marjanovic/pp-sp-reference-design/blob/15e382ec0663fa666e09633eec353ffcc7b49dcf/project/otma_bringup.qsf),
  revision `15e382ec0663fa666e09633eec353ffcc7b49dcf`, lines124–134.
- User photo1 shows an eight-lead U5 and a marking consistent with the T411
  family; the suffix is not securely resolved. A crop/rescale is preserved
  with source hash and coordinates. This identifies the photographed board,
  not an electronic identity response from our installed card.

The preserved ABI07-derived pad plan has weak pulls Off on this pair. This
provided a specific reason to test On, replacing a former blanket input-only
restriction with one reviewed exception. All561 other observed pads retain
identical settings. The known N7/P7 clock pair becomes passive input with its
pulls still Off. Only AW26/AV26 become open-drain low/release with weak pulls
On; LED0 is the sole ordinary push-pull output. No unknown enable, supply,
jumpers, USB/UART or regulator is changed.

TI's [TMP411 guide](https://www.ti.com/lit/ds/symlink/tmp411.pdf) supports the
8/7 pin map, 2.1-V minimum input high and separate bus/supply voltage use.
The legacy bus pins tolerate up to7V. [Stratix V design guidance](https://www.intel.com/programmable/technical-pdfs/654789.pdf)
supports combining weak pull-ups with open-drain outputs. These establish
interface compatibility for the bounded2.5-V pull experiment; they do not
measure our supply rails or prove U74 routing.

## Observer contract and validation

The [observer](../hardware/management_probe/rtl/temperature_read_observer.sv)
waits about134ms after configuration. A reader checks both bus lines before
START and times out if they do not become high. Up to eight nominal10-kHz
reads would access address0x4c, pointers FE,FF,03,04,00,15,01,10. All are
pointer-only reads; the last four are consecutive local and remote high/low
pairs for coherent temperature samples. Manufacturer55 plus a recognized
TMP411 device code gates reads beyond the IDs. No recognized ID means abort.
No status/alarm-clearing, reset, configuration, flash or EEPROM write occurs.
Remote diode routing, fault validity and sample age would remain unqualified.

The existing byte reader adds a compile-time7-bit address parameter, default
0x6e, retaining the clock-reader default. Paired Icarus/Verilator tests pass:
normal eight-read framing and distinct bytes, unrecognized device ID blocking
further reads, stuck SCL, stuck SDA and an address NACK. Every failure ends the
sequence without automatic retry. An initial Verilator index-width warning was
fixed using the guarded3-bit index; no warning suppression was introduced.
The host-only test is included in `make check`. Full portable job
`fpga-mcp-job-81vtu01f` passes, exit0,634.24s.

Eight-worker Quartus compile: exit0,147.65s,1066/172600ALMs,1872 registers,
no RAM/DSP/PLL/transceivers. All565 pad/bank/direction/pull checks pass.
The functional netlist confirms exactly two open-drain buffers and the fit
confirms both monitor pulls On. All32 timing summaries are positive; minimum
+0.025ns. Async pad/LED paths are excluded; this is finite lab eligibility.
Two reviewed warnings concern unread preserved input registers and JTAG ports.

SOF SHA256:
`ec2c9a3f2303873578fd0727d05e4fe9c044480262cd08876065f10427bc94c1`.
Assembler/live USERCODE: `0279C667`. Source/project hashes establish provenance,
without assigning older saved SOFs a source revision.

## Physical result and interpretation

Two identical read-only reports:
`553501280000000000000000000000000000000000000000000000000000000000000010`.

Header records initial low/low, aborted=true, recognized=false and terminal
selector8. This is **not** eight completed reads. Slot0 status`00000010` is a
preflight timeout; slots1–7 remain unattempted. There is no address NACK or
received byte. The stopped reader releases both lines.

Eight native samples show AW26/AV26 low/low. AB24/AC24 and AA25/AB25 in the
same3C bank are high/high, as is N7/P7. This argues against a bank-wide input
reading failure; it does not measure voltage, impedance or external pull-ups.
The documented weak-pull-up setting alone does not restore this path. A missing
rail, external low driver, bias network or different routing remain hypotheses.
No claim of dead U5, a short, U74 disable or riser/auxiliary-power cause follows.

Exact ABI07 restoration passes READY Gen1x1, allocation0, PCI command0 and root
policy`auto`; this scan excludes3 pages /1048573 usable. Counts vary. The
Adaptec `aacraid` binding and the host's RAID volume remain intact. Saved kernel
delta shows expected FPGA re-enumeration and no new RAID error. Monitor pulls
return to the restored baseline settings. No host reboot was needed.

[Checkpoint](checkpoints/2026-10-21-u5-monitor.json) pins reports, checks,
restoration and the external archive. Next recover evidence of the U5 supply
and bus endpoints/U74 ownership, or a documented alternative sensor route.
Do not repeat this test or toggle any of the six unnamed factory pads without
new evidence. The clock is already readable; its success does not prove that
this separate monitor path has power or correct routing. The wider whole-card
acceptance matrix remains unchanged.

## Subsequent visual identity — 2026-10-22

The user now confirms U5 marking `T411A`, resolving the earlier photo suffix
ambiguity. TI's package table matches TMP411A SOIC; its fixed address is0x4c.
[Marking evidence](BOARD_COMPONENT_MARKINGS.md). This does not change the
failed preflight result or establish remote-diode wiring, bus route or supply.
