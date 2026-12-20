# DDR repeat workflow and reset-held QSFP integration — 2026-10-17

This iteration advances two independent acceptance gaps. It does not establish
production DMA, fault recovery, usable QSFP links or whole-card acceptance.
The previously loaded, lab-reviewed ABI 0.7 image remains the hardware baseline;
no FPGA programming, configuration-flash or EEPROM write occurred in this
iteration.

## Host workflow

`scripts/run-pcie-ddr-workflow.py` manages one explicit, bounded lifetime:
root-port wake, exact topology/identity/resources, guarded same-session ABI
capture, singleton VFIO binding, child supervision, increasing allocation IDs,
DMA drain/reset and host-state restoration. The C helper accepts 8–4096 bytes
in multiples of 8, chunks at 1016 bytes, and deterministic ramp/checker/
xorshift32 patterns. It checks payload, source, destination tail and guard,
including per-chunk guard and return-payload checks. This uses three locked
4-KiB host pages at the original low IOVAs; it is not a production DMA API.

Each child must return zero and emit its cleanup marker before another ID is
used. Uncertain outcomes retain VFIO ownership and keep the root awake. A
quarantined C child retains mappings/storage and is supervised without a kill
watchdog. Allocation pages cannot be freed by ABI 0.7, and an initially invalid
window cannot be disabled again. These remain explicit lifetime limitations.

### Measured pre-DMA admission failure and controlled cleanup

The first new workflow attempt used previous result ID 1, two planned 8-byte
checker trials and unique evidence directory
`<archive>`.
Linux VFIO binding changed PCI command from 0 to 2 (MSE enabled, BME off).
The original admission expected 0 and refused before either child launched.
Both reserved child logs were empty; no allocator ID was consumed and no DMA
mapping or payload transfer occurred. The runner retained VFIO and root power
`on`, as designed. This is a real kernel behavior missed by the first lifecycle
mock, not a payload failure.

Primary reviewed that exact pre-child state, verified command 2/BME off and no
child execution, then disabled MSE, unbound, restored both saved BAR words and
command 0, restored the null driver override by writing newline, captured ABI
0.7 again with acknowledged result 1/no error, and restored root power `auto`.
The evidence is `pre-dma-admission-recovery.json` in the episode directory.
Admission was corrected to accept the saved command or that command with
MSE enabled after VFIO bind; BME and unexpected command bits remain refused.
The lifecycle model now reproduces this kernel behavior and tests both allowed
commands plus BME/unexpected-bit/all-ones rejection.

## Confirmed repeated payload result

The corrected workflow completed ten live round trips on the previously
loaded ABI 0.7 real-DDR image, SOF SHA256
`8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477`.
The saved SOF hash and previous load record identify the baseline; this is
not a bitstream hash read back from the live FPGA. No image was reprogrammed
in this episode.

| Payload bytes | Pattern / seed | Acknowledged IDs / physical pages |
| --- | --- | --- |
| 8 | checker / `0x15` | 2, 3 |
| 1016 | ramp / `0x11` | 4, 5 |
| 1024 | xorshift32 / `0x12345678` | 6, 7 |
| 4096 | xorshift32 / `0xcafebabe` | 8, 9 |
| 64 | ramp / `0` | 10, 11 |

All 40 DMA commands reported `0x11` (DONE + length). Each direction's logged
chunk lengths independently sums to its payload size. Total payload round-
tripped was 12,416 bytes (24,832 bytes counting both directions). Every child
reported payload/guard verification, exact DMA reset, mapping release and its
cleanup marker. This is repeated connectivity/lifetime evidence, not a
throughput benchmark, sustained integrity test, multi-page isolation test or
live fault-recovery qualification.

Successful helper SHA256:
`673073c42f372d495544c456d7a3b7a91bb16b484c240c3265cb38e6c1789b2c`.
C source SHA256:
`3e16f613c4d5036b063d3a6ff302540893f31b2d64e01ea832d06270e9a82254`.
Successful runner SHA256:
`0102c3187be32be49526be829bdd07dbd9c97394f45018058db567cb246c6368`.
The first refused attempt used an earlier runner; the episode preserves both
identities separately.

An independent final read confirmed PCI command 0, original BARs
`0xfa008000/0xfa000000`, endpoint unbound, null override, root Link Control
`0x40`, Link Status `0x7011` while awake (Gen1 x1), and exact DMA reset values:
status/read/write/length zero, control `0x84`. Root power policy was restored
to `auto`. RAID remained mounted and the final JTAG scan returned `029070DD`.
The platform remains READY with 1,048,574 usable pages, two bad pages and no
DDR DMA error. ID/result 11 was acknowledged for page 11; the original valid
window was restored to page 1. Ten additional healthy pages remain allocated
until FPGA reset. No page-free or window-disable operation was invented.

Evidence lives in
`<archive>`: individual exclusive
before/after reports and child logs, `repeat-summary.json`, `host-final.json`,
raw/decoded final control capture, source/image identities and JTAG logs.

## QSFP source integration

The optional `make catapult-diag-qsfp-build` target combines PCIe1, the real DDR
DMA target and both logical PHY services. ABI 0.8 adds 64-byte host windows at
`0x500/0x540`. No write can release PCS RX, PCS TX or PMA reset; TX MII and
management writes stay zero. An explicit consuming `SNAP` command returns five
raw candidate PCS words through a coherent clock-domain mailbox. Capability
valid/ready remain false; capture-valid is diagnostic only. Timeout returns no
partial data and fences later requests. See [contract](CONTROL_ABI.md) and
[map/evidence limits](QSFP_STATUS_MAP.md).

The visible PMA bridge's reset gating covers different addresses (`0x40+`), so
it cannot establish response behavior for the selected PCS offsets. Protected
PCS response/decode/latency and physical reset recovery remain unverified.
The paired model deliberately drains its stale response before post-reset
success. Reconfiguration is required before resuming live capture after a
timeout or a reset during a pending capture.

### Build iterations and provenance

- `abi08-qsfp-resetheld-20261017`: stopped during generation before synthesis
  after the mailbox's asynchronous reset gate was corrected. Original frozen
  inputs and the abort record are retained.
- `abi08-qsfp-resetheld-20261017b`: generation exposed an exact-whitespace
  assumption in the existing PCIe wrapper patch. It failed before synthesis.
  The patch now matches the structural status-port declaration while retaining
  the existing line; old/new column widths and refusal cases have tests.
- `abi08-qsfp-resetheld-20261017c`: corrected immutable source snapshot and
  `source-inputs.tar.gz`, seed 2, Gen1, real DDR target, control pipeline and
  optional QSFP integration. Analysis/synthesis completed successfully at
  00:45:56 +0800. It was stopped during fit after reset-cohort review; no image
  was programmed. Inputs and abort evidence remain preserved.
- `abi08-qsfp-resetheld-20261017d`: fresh source snapshot exports the exact
  Qsys control reset to the QSFP mailbox. Analysis/synthesis completed at
  01:13:16 +0800. Report inspection then found 48 critical assignment warnings:
  the QSF parser retained braces as literal target-name characters, invalidating
  32 serial locations and 16 I/O-standard assignments. The build was stopped
  during fit; it was never load eligible or programmed.
- `abi08-qsfp-resetheld-20261017e`: fresh source with standard quoted QSF
  targets and a mandatory native Quartus assignment-database check. Its
  seed-2 fit, assembly and constrained four-corner STA completed. The first
  fitted result exposed an allocation-mailbox hold issue; the correction and
  final build evidence are recorded below. No image from this worktree was
  programmed.

QSFP reference clock creation precedes PLL derivation; the mailbox/testbus SDC
is assigned after the DDR SDC derives the clocks. The superseded synthesis-time
SDC evaluation could not resolve `get_ports {pcie1_perst_n}`. A bounded query
of the known old fitted image confirmed zero matching ports/pins, two PERST
synchronizer registers and the `pcie1_perst_n~input` net. The pin is recorded
as `RESERVED_INPUT` at AB28, so a source/QSF name was insufficient to choose a
TimeQuest port collection. No claim was made that the signal was physically
unused.

Reset review also found that the mailbox's raw PERST/boot gate differed from
the Qsys reset used by `platform_control`. The corrected integration exports
`qsfp_reset_n = reset_n` through the diagnostic conduit and uses it at both
mailbox ends. The destination deassertion is still synchronized locally.
The new exception covers only Qsys reset-controller register sources into
the two destination reset stages; stage-to-stage data paths remain timed.
It avoids the unresolved reserved-port filter and aligns validity/counters
with actual control reset events. A new full compile validates that source;
the older input snapshot was left immutable.

## Validation state

Focused controller/decoder and mailbox tests pass in Icarus and Verilator.
The first full check exposed two older testbenches missing explicit tie-offs
for the new optional conduit; they were corrected. The subsequent full check
passed in the isolated RAID review workspace. The measured VFIO fix subsequently passed 11 workflow tests, all host/helper
checks and the full portable suite. The shared-reset revision and native pin-gate revision each passed the full
portable suite. The final tighter bundle constraint also passed the full portable suite
(`make-check-20261017-strict-bundle.log`, exit 0). Its 253-file check workspace
remained unchanged throughout the run. Compile/timing results follow when
complete.

### Native pin-assignment validation

The first static emitter test incorrectly treated QSF as ordinary Tcl. Quartus
uses an assignment parser; brace-wrapped targets became invalid names such as
`{qsfp0_tx[0]}`. This was caught by actual critical-warning inspection before
any candidate load. The emitter now uses the quoted form in the existing
Quartus project files. `check-qsfp-pin-assignments.tcl` opens only the software
project and checks all 34 candidate package locations and 17 I/O standards in
the actual Quartus assignment database before the expensive flow starts.

An isolated native positive test passed; the deliberately brace-wrapped
negative fixture was correctly refused. Evidence:
`<archive>,bad}.log`.
The portable test now checks canonical QSF formatting without pretending that
Tcl sourcing proves Quartus parsing. The locations remain recovered candidates;
parser acceptance is not a board-routing measurement.

### Bundled-data timing review correction

A final independent source review found that the original setup-end 3 /
hold-end 2 exception inferred too much settling time from the synchronizer
stage count. Publication can occur just before the first source sampling edge;
capture on the third edge then gives only just over two source periods. The
maintained SDC now uses setup-end 2, an 8-ns maximum-delay exception, and a
hold-only false path scoped to the exact stable bundle. The earlier hold-end 1
adjustment still produced fitted hold violations; final post-fit reports
confirmed that the handshake protocol, rather than a same-edge data hold, is
the relevant stability guarantee. The 8-ns setup bound remains active. This is
an implementation timing requirement, not a claim about protected CSR response
or physical links.

The reasoning follows Intel's [multicycle definition](https://www.intel.com/content/www/us/en/docs/programmable/683243/23-3/multicycle-paths)
and the installed Quartus 25.1 Standard `set_max_delay -long_help`: a setup
multicycle of N adds N−1 destination periods to the default edge relationship;
maximum delay still includes clock-network latency. The final seed-2 build's
targeted bundle reports selected the five worst-slack setup paths at each of
the four corners. They had no violations; the largest reported datapath delay
was 2.706 ns against the 8-ns bound. The reports are retained, but do not claim
full-device timing signoff.

### Combined fit and timing result — seed 2

The allocation-result hold path that remained at −0.120 ns in attempt
`BNfDCw` crossed the `ddr_allocation_result_cdc` four-phase mailbox. Its RTL
holds payload stable until handshake completion; the original end-2 hold
multicycle did not model that protocol. The generated PCIe SDC now retains the
protocol-derived setup-end 3 constraint and applies `set_false_path -hold` only
between the exact request and result payload collections. The full portable
`make check` passed after this source change, and native QSF validation passed
for all 34 QSFP locations and 17 I/O standards.

The final isolated build used Quartus 25.1 Standard, device 5SGSMD5K1F40C1,
Gen1 x1 and seed 2. Fit, assembly and STA completed with 0 errors. Constrained
timing was positive at all four 900mV corners; worst setup was +0.272 ns and
worst hold +0.004 ns. The latter is on QSFP PHY0 TX CGB `pclk[1]`, so timing
is technically positive but has negligible margin. A separate `check_timing`
report still says the design is not fully constrained: 1 generated-clock
issue, 2,189 no-clock objects, 3,379 multiple-clock objects, 24 inputs without
input delays and 89 outputs without output delays, many inside vendor hard-IP,
DDR, transceiver and JTAG logic. Quartus also warns that 1,245 inferred RAMs
use MLAB locations and may power up differently from dedicated RAM. This is
not full timing signoff or production qualification.

The exact unprogrammed candidate and complete generated Quartus project,
database, fit/STA/coverage reports, source snapshot and hashes are archived at
`<archive>`.
Candidate SOF SHA256:
`f16590e50f35c05eeebbe705fcc56d191f2a6a874f6087b7cc7540f98fc2f83d`.
Both logical QSFP PHY PCS RX, PCS TX and PMA resets are tied asserted in the
candidate RTL; this source intent does not measure physical cage behavior.
No JTAG or other card operation occurred.

### Seed-3 timing comparison

One additional offline build changed only the Quartus fitter seed. Seed 3 also
completed fit, assembly and four-corner STA with 0 errors, but its minimum hold
was +0.002 ns at Fast 900mV 0C on the same QSFP PHY0 TX CGB `pclk[1]` path;
minimum setup remained +0.272 ns. Seed 2 is slightly better at +0.004 ns hold.
This is not a useful margin improvement, so random seed search stops here. The
remaining work is to review the PHY clock model/constraints and incomplete
coverage; do not load either candidate. The comparison SOF, complete generated
project, source snapshot and hashes are archived at
`<archive>`.
Seed-3 SOF SHA256:
`d0043faa7be1445f9badea8e346d78949a0f0724b32b5f6a7c8a34674bb73b97`.

## Repeated-DDR checkpoint

The physical milestone is archived outside disposable build output at
`<archive>` with the baseline
ABI 0.7 SOF, exact successful helper, current reviewed source, source manifest,
full final check log, exclusive hardware evidence and artifact hashes. All 44
hardware-evidence members and the complete source archive are independently
checked against content manifests. The [checkpoint record](checkpoints/2026-10-17-ddr-repeat.json)
separates the unchanged loaded image from the new optional ABI 0.8 source;
it makes no combined QSFP fit or hardware claim.
