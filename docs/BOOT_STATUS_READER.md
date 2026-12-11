# Stratix V boot-status reader — 2026-10-19

**CONFIRMED offline:** the installed legacy `altremote_update` megafunction
maps and fits on5SGSMD5K1F40C1. A fresh read-only scratch project uses33 ALMs,
55 registers, one dedicated remote-update block,31 virtual ports and zero
physical user I/O pins. No assembler, SOF, programmer, card read or flash
operation ran. A later functional-netlist test against an explicit hard-block
serial model passes; physical parameter readback remains **UNVERIFIED**.

This establishes a family-compatible recipe beyond the previously excluded
Arria10-only `altera_remote_update` wrapper. It is separate from the frozen
combined DMA/packet/temperature candidate and changes no running firmware.

## Exact compilation boundary

`build/stratixv-boot-status-virtual-__52qg1p/` instantiates the legacy core with
24-bit input/output parameters and Remote operation. `write_param`, `reconfig`
and `reset_timer` are constant zero; POF checking is disabled and ASMI ports
are unused. The generated unchanged controller also assigns those three
commands to ground. Ordinary unmodified Quartus map/fit run without the
project's separate PCIe-block availability shim.

The scratch QSF selects Active Serial x4 and Remote configuration mode. The
[Stratix V handbook](https://www.intel.com/programmable/technical-pdfs/683665.pdf)
describes these choices and their automatic configuration-restart coupling.
Consequently this is **not** a drop-in change to the current platform. Boot
mode, existing watchdog state, clock requirements and configuration-pin effects
need separate integrated-image review. Tying `reset_timer` low does not disable
an already enabled watchdog. No reload, timer feed or fallback is qualified.

An earlier scratch QSF used brace-enclosed target names. Quartus treated those
braces literally, ignored the virtual-pin assignments and assigned31 user I/O
pins. That result was rejected; no assembler/programmer ran. Its source/logs
are retained. The fresh corrected project uses the accepted quoted wildcard
and explicitly gates completion on zero physical /31 virtual pins.

## What can be reported

The generated controller's decoder agrees with the38-bit control plus5-bit
status layout in the preserved December2011 family handbook, chapter9,
pages9-50 through9-52. These are source/vendor facts, not values read on our card.

| Parameter | Width | Combined serial bits | Meaning |
| --- | --- | --- | --- |
| 0 | 5 | 4:0 | Current reconfiguration reason |
| 2 | 12 | 42:31 | Raw watchdog timeout field |
| 3 | 1 | 30 | Watchdog-enable field |
| 4 | 24 | 29:6 | Raw PGM field |
| 5 | 1 | 5 | Application-not-factory field |

Status bits0..4 identify configuration CRC failure, external nSTATUS,
fabric-requested reconfiguration, external nCONFIG and watchdog expiry,
respectively; the handbook defines zero after power-on. A future JTAG-loaded
image's status must not be presented as the original factory boot history.
The raw PGM field does not establish byte addressing, slot selection or
compatibility with the board's32-MiB flash; those remain unqualified.

The generated Stratix V controller does not expose `read_source` or
`ctl_nupdt`. Do not import the previous-state interface documented for other
families. The [legacy IP guide](https://www.intel.com/programmable/technical-pdfs/683695.pdf)
separates these device-family interfaces. Official indexed excerpts were
consulted; no new full vendor PDF acquisition is claimed.

Future integration needs a narrow parameter whitelist, one operation at a time
against `busy`, bounded completion, retained validity/error information and
explicit clock/reset provenance. It must expose raw values before interpreting
boot policy. No configuration write/reload API is supplied by this probe.

## Functional-netlist follow-up

The unchanged corrected fit exports a Quartus EDA functional Verilog netlist
with exit0 and zero writer warnings. Icarus executes its actual LUT/flop/reader
logic plus unchanged vendor primitive models, with explicit substitutes only
for the encrypted always-enabled clock buffer and remote-update capture/shift
register. This is a model boundary, not a simulation of the silicon hard block.

All295 reads pass: five fields0/2/3/4/5 across43 walking serial bits and16
asymmetric values. The fixture changes the parameter bus to7 while busy and
checks the originally requested result. It rejects any update, reconfiguration
or timer-reset command. These results qualify the decoder/serial-reader logic;
they do not establish hardware timing, boot history, watchdog behavior or PGM
address semantics. Verilator is **SKIPPED** because unchanged exported vendor
I/O models use unsupported tristate inputs; Icarus's vendor I/O coercion
warnings remain in the log. Neither vendor netlist nor primitive source was
patched. Archived-source reproduction also passes.

The15-file follow-up, models, netlist, original vendor sources/notices, complete
logs and offline reproduction script are preserved at
`<corpus>/docs/stratixv-boot-reader-model-20261019/`.
Manifest SHA256:
`7c8b946eed11608bc204eb4ac9557852fbc3d6c5353961f39f7c965b68a8ef89`.

## Preserved compilation evidence

`<corpus>/docs/stratixv-boot-status-20261019/`
contains36 files: exact sources/constraints, generated AHDL controller,
unchanged installed metadata/primitive sources with notices, map/fit reports,
zero-user-I/O review and rejected initial-probe records. Input hashes match
after compilation. Manifest SHA256:
`59f355ec9202be0f1024ebf4376fad9189ca6d6f60c9882b92a44b87153ed384`.

The older handbook original remains in
`docs/emr-unloader-followup-20261019/` in the external corpus. This work proves
reader availability; automatic cold boot, factory applicability, persistent
settings ownership and recovery remain open acceptance items.

## Interpretation follow-up — 2026-10-21

The boot-readiness contract (internal record, not published) now distinguishes
factory pending-update reads from application active-control reads. Parameter5
alone must not classify the running image. The saved-only decoder retains raw
fields and provenance; this does not integrate or activate the reader in hardware.
