# Native transceiver qualification design — 2026-10-18

**UNVERIFIED on hardware.** Offline implementation evidence only. A SOF has
been assembled, but none has been loaded for this path. The full-interface build passed synthesis
but failed CMU PLL placement; an ATX correction passed synthesis and exposed
timing-selector errors during fit. Corrected constraints pass post-map
preflight; the restarted fitter passed placement/routing but fails setup timing
in the PRBS checker. No image from this attempt is eligible to load.
Live state remains the restored ABI 0.7
baseline in [STATUS](../VALIDATION.md); the user-installed DAC joins both cages.

Earlier ATX attempt: `build/catapult-native-atx.bn9hfhp4/`, using generated IP
`build/qsfp-native-atx-20261018/`, recipe SHA256
`5166cd02f510f2f276fc8c5099cf763d644bc76e60fa147beb451538d0e592aa`.
The first compile stopped in elaboration without a reported result. All 656
recorded direct compiler/QIP hashes still matched before restarting the same
flow, detached from the terminal. Original log is `compile.log`; restarted log
is `compile-resume.log`. The restarted synthesis passed with 263 warnings.
Fitter error 332000 then rejected the raw-health selector. That process group
was deliberately stopped with SIGTERM; the 656 recorded input hashes still
matched at stop (`stopped-invalid-sdc.json`). No hardware action
is part of this flow. New temperature publication sources are outside its
frozen compiler inputs.

Constraint-corrected attempt: `build/catapult-native-atx-sdc.qh7bsns9/`.
Its synthesis database is inherited from the preceding ATX run; **all RTL is
byte-identical**, with directly listed owned RTL frozen under `compiler-source/`.
The relocated QSF and corrected SDC are hashed in `before-fit-inputs.json`.
The health selector now enumerates real `health_sync1[n]` registers, cutting
only indices 0..5 of each 12-bit lane field and requiring all 48 matches. The
remaining six management-clock fields stay timed. Another preflight exposed
the older PCIe PMA supplement's broad scope: native PHY clocks are peers under
`ep_pcie1`, so its selector now requires the HIP's owning `dut` hierarchy.
The native testbus inventory is handled separately. No data clock is grouped
asynchronous by either supplement.

`tests/test-native-qsfp-sdc.tcl` covers both services' clock names, all 96 health
first stages, exactly 48 asynchronous cuts, synchronous-field exclusion and
failures for missing health inputs or unexpected HIP testbus clocks. It passes
without Quartus/hardware. The named non-programming
`native-qsfp-postmap-check PROJECT=... REPORT_DIR=...` then resolves the complete
SDC against a real synthesis database, checks its completion marker and emits
clock/coverage reports before fitting. Passing selection is not timing signoff.

Real preflight `preflight-v3.log` passed with zero errors and 26 warnings:
48 raw health first stages, 16 native PMA testbus clocks, and HIP clock indices
`0,1,2,3,5,6,7,8`. The potential interface index 4 has no derived testbus clock
in this post-map database; assuming all nine potential interfaces failed an
earlier preflight. The helper now admits only this observed post-map set or the
previously reviewed post-fit set `0,3,6`; its standalone default remains strict
post-fit. Both inventories and their failure cases are in the regression.
Preflight clock/coverage reports remain under `preflight-v3/`. Coverage reports
2141 no-clock and 3379 multiple-clock issues globally, primarily vendor/DDR
post-map internals; none of their listed rows name the new native application
logic. Eight native unused-PCS `asynchdatain` nodes are listed under output-delay
coverage and still need post-fit review. This does not resolve global coverage.

Fitter restart is detached, PID recorded in `fit.pid`, with `fit.log` and
`stage-{fit,sta,asm}.exit` recording progression. No synthesis or IP generation
is repeated. Its first constraint reads resolve the HIP inventory to `0,3,6`
and native inventory to three physical testbus clocks. Placement preparation
has completed without errors; timing, final placement and SOF remain unproven.
The generated PHY instances both tie `rx_seriallpbken` to four zero bits;
internal serial loopback is disabled in this source configuration.

Full host-only validation, including the timing-selector regression and paired
temperature publication/divider tests, passed in
`build/native-atx-sdc-final-make-check-20261018.log`. No hardware was programmed.

### Completed fit and rejected timing

`stage-fit.exit` is zero: the ATX design fitted/routed with 32 warnings in
19m51s, using 34,205 ALMs (20%), 49,760 registers, 260 RAM blocks (13%), one DSP
and 203 pins. This resolves the earlier CMU resource-placement failure.
The launcher then incorrectly passed `--read_settings_files` to `quartus_sta`,
which does not support that option; this is a reporting invocation failure,
not a netlist failure. No assembler followed and no SOF was produced.

The first actual post-fit constraint read exposed legitimate physical copies:
10 request sources, 10 acknowledgement sources, but eight logical mailboxes
and eight first-stage synchronizers of each role. Copies have `~DUPLICATE`
suffixes. The corrected guard normalizes that observed source suffix, includes
every physical source in the exception, and keeps strict first-stage counts.
Its regression proves that a duplicate cannot conceal a missing mailbox.
Original fitted files remain unchanged. Analysis copy
`build/native-postfit-review.lwbvnyoi/` records inherited database hashes and
the corrected analysis-only SDCs in `review-inputs.json`.

That complete report flow finished with zero tool errors/36 warnings; **timing
fails**, despite the tool's successful report-execution status:

| Corner index | Setup ns | Hold ns | Recovery ns | Removal ns |
| --- | --- | --- | --- | --- |
| 0 | -37.754 | +0.095 | +0.567 | +0.152 |
| 1 | -36.118 | +0.076 | +0.860 | +0.162 |
| 2 | -23.743 | +0.019 | +1.159 | +0.016 |
| 3 | -22.080 | +0.035 | +1.316 | +0.028 |

Worst setup runs from checker `warmup[3]` to `good_run[6]` on lane 4's
257.8-MHz RX word clock: required 5.795 ns, arrival 43.549 ns. The bit loop
unrolled 40 sequential warmup compare/increment stages. RTL now saturates
warmup once per word (partial-history words were already excluded), recognizes
all-zero/all-one syndrome vectors directly, and counts actual bit errors with
a balanced tree. This first correction preserved counter latency. Paired
serial-reference tests pass, including all 40 phases/two polarities and new
width cases 1,7,16,31,32,64,255 (`build/prbs31-parallel.YGKdir/`).

Isolated performance probe `build/prbs31-clockfit.ruh6nc85/` then fitted and
reported setup slacks -0.252, -0.054, +1.104, +1.335 ns across four corners.
The large acquisition chain is gone, but the raw data → popcount → 64-bit error
accumulator path remains slightly over budget. It uses registered data/control launches
and models a 3.878787878-ns clock; its board clock pin is **not physically that
frequency**. All data/status pins are virtual. It has no assembler/programmer
stage. Passing a corrected probe still requires full-design timing verification.

The next source iteration registers the popcount and its accepted-word flag,
committing checked/error counts together one clock later. Lock/loss decisions
use a direct error-vector reduction, rather than the popcount tree. A last
word accepted before disable or loss drains once; reset clears the pipeline.
The ABI describes this latency explicitly. Both simulators pass the independent
serial test, all phases/polarities, width boundaries and final-error disable
drain (`build/prbs31-parallel.whRkAC/`). Composed lane/service tests also pass
(`build/prbs31-pipelined-composed-20261018.log`). Isolated probe
`build/prbs31-pipeline-clockfit.04cr7n3v/` passes all four corners:
setup +0.377/+0.811/+1.566/+1.797 ns; hold +0.120/+0.158/+0.028/+0.035 ns.
No assembler or hardware action is part of that probe.

Fresh complete build `build/catapult-native-pipelined.gjhp_r2c/` freezes 657
compiler inputs in `before-compile-inputs.json`, all unchanged after completion.
It independently copies the generated PCIe tree, changes only its owned PRBS
source, freezes direct owned inputs, and retains the same vendor IP and ATX
recipe. Full synthesis/fit/assembly/STA completes (352 warnings), using 31,449
ALMs (18%), 50,205 registers, 260 RAM blocks, one DSP and 203 pins.
**Timing still fails**: setup minima -1.220/-0.747/+0.225/+0.354 ns;
hold -0.949/-0.896/-0.850/-0.830 ns. Recovery/removal remain positive.
The assembled image is ineligible for loading. Detailed four-corner paths and
coverage are being collected in `timing-review/`; no physical test follows
until this failure is resolved and remaining constraints/routes are reviewed.

### Physical bundle review of the rejected build

`scripts/report-catapult-bundles.tcl` is a non-programming, report-only review.
It uses TimeQuest `get_path` to find longest physical data paths independently
of setup slack/clock skew and writes per-corner TSV and path reports. It fails
if any required native/DDR collection is absent; it does not declare an image
eligible or change constraints. Actual run on the rejected pipelined build
completed for four corners and three bundles, with all 657 compiler hashes
still unchanged (`post-review-input-check.json`).

| Corner | Native snapshot ns | DDR request ns | DDR response ns |
| --- | --- | --- | --- |
| 0 | 2.703 | 6.517 | 5.620 |
| 1 | 2.416 | 5.665 | 4.875 |
| 2 | 1.865 | 4.583 | 3.969 |
| 3 | 1.746 | 4.165 | 3.602 |

Source/destination collection sizes are respectively 1536/1536, 102/102 and
68/68. Native snapshot routing is below its 24-ns bound; DDR response routing
is below the extra 6-ns margin goal in this fit. These results do not resolve
its failed PMA setup/hold paths or establish the next build's timing. Coverage
still lists one ignored HIP generated clock, 2159 no-clock and 3379
multiple-clock issues globally, plus 25 input/81 output-delay issues. The only
native-specific coverage rows are eight unused PCS `asynchdatain` outputs;
there are no listed native application no-clock/multiple-clock rows. Global
coverage remains incomplete and requires review; no blanket cuts were added.

### PMA boundary correction

The complete pipelined design's worst setup path starts at the lane-4 PMA
`BURIED_SYNC_DATA39` and ends at checker `expected[17]`: data delay 6.230 ns,
relationship 3.860 ns, clock skew +1.055 ns. Its worst hold path starts at lane-0
`BURIED_SYNC_DATA8` and ends at `history[8]`: data delay 0.753 ns versus clock
skew +1.556 ns. Both are actual PMA-to-fabric transfers, not mailbox CDC paths.
All-path hold optimization was already enabled; widening exceptions would hide
these failures. The correction adds preserved same-clock 40-bit RX capture and
TX output registers, separating interface transfers from checker/generator
logic without changing the clock relationships or timing exceptions.

Paired lane and composed-service tests pass with the boundary stages:
`build/qsfp-boundary-lane-20261018.log` and
`build/qsfp-boundary-service-20261018.log`. The lane bench checks sampled-word
agreement at both boundaries alongside error/polarity and recovery behavior.
New full build `build/catapult-native-boundary.h59p8ybb/` records 657 frozen
inputs and changes only the owned lane RTL relative to the preceding build.
Assignment checks pass (34 QSFP locations, 17 I/O standards). Compilation uses
eight processors; no hardware action is included. Synthesis passed at
05:00:56 local time; fit/timing remain pending. A detached read-only watcher
queues four-corner coverage and raw-bundle reports after successful compilation
and checks input hashes again. It cannot load an image or declare eligibility.

The reset-held legacy-40G capture established access to its protected CSR block,
but did not establish a physical link or route. The raw Native PHY provides
separate TX/RX analog and digital resets, calibration, PLL/CDR/signal status,
and a 40-bit parallel stream per lane. This can qualify the transceivers for
raw streaming as well as guide later Ethernet integration. It does not implement
Ethernet framing, a MAC or a packet service.

## Implemented pieces

- `hardware/qsfp_probe/ip/create_native_probe.tcl`: two four-lane, non-bonded,
  10.3125-Gbit/s raw-PMA groups, 40-bit parallel width, candidate 644.53125-MHz
  reference; one shared sixteen-interface reconfiguration controller. Installed
  component versions 19.1/20.1 are shipped with Quartus 25.1, not older compilers.
  PLL, RX and eight separate TX reset controllers use 125-MHz management timing,
  real reset durations (simulation acceleration disabled), automatic lock-loss
  handling and separate TX permission. Board reference frequency remains a
  community assumption pending measurement.
- `qsfp_native_frontend.sv`: connects the 131 full-interface generated ports, both raw groups
  and vendor reset sequencers. No transceiver management write port or board
  GPIO drive. Reconfiguration reset is tied inactive as in the working
  composite; host/PERST never pulses its calibration CPU reset. The frontend
  contract and internal generated wiring elaborate. A tagged-data stub verifies
  all eight 80-bit lane slots, active low 40-bit data and unused high bits in
  Icarus/Verilator. That is wiring/packing validation, not a transceiver simulation.
- `prbs31_parallel.sv`: serial-bit-zero-first PRBS31 generator, independent
  predictive checker, arbitrary word-phase acquisition and normal/inverted
  recognition. One flipped input bit counts once after lock. Counts saturate;
  unlocked/acquisition intervals do not count toward checked bits or BER.
- `clock_domain_snapshot.sv`: one outstanding coherent capture. Timeout reports
  once but retains transaction ownership until acknowledgement; late replies
  are discarded before reuse. Four extra destination periods settle the held
  bundle after synchronized acknowledgement. Physical bundle-delay constraints
  and post-fit review are still required. Only common reset resets both ends.
- `source_clock_monitor.sv`: divided source toggle observed by an independent
  management clock; status expires even if the source stops. Window edge counts
  measure frequency relative to management-clock accuracy. A live fabric clock
  is not CDR lock or verified data. Integration must avoid heartbeat aliasing.
- `qsfp_native_policy.sv`: receive-only start, default-zero reviewed TX route
  mask, explicit lane arm and finite renewable lease. PLL/calibration/reconfig
  faults revoke affected lanes without automatic rearming. Host reset gates TX
  immediately and clears permission while leaving receiver service available.
  Unknown routes stay disabled; this policy does not establish electrical
  behavior of the physical driver's reset state.
- `qsfp_lane_diagnostics.sv`: composes the pattern engine, coherent 192-bit RX
  counter/lock snapshot and independent RX/TX clock age/frequency observers.
  Clock liveness and snapshot validity stay distinct. The owning PHY/policy
  still controls electrical TX enable.

## Reproduction and evidence

`make qsfp-native-generate` performs generation only and never programs hardware.
The corrected successful generation is
`build/catapult-diag.z9rSj7/qsfp-full-interface/`, recipe SHA256
`a2f88d808f36db3f20b57095bc51029c661c524b7331b80ca26f149859b52831`.
The earlier simplified-interface recipe `7deaae18...` generated but **failed
Quartus synthesis**: its 160-bit exported RX buses referenced bits up to 319.
No SOF resulted. The authoritative recipe disables the simplified exporter;
owned RTL packs/unpacks each lane's documented active `[39:0]` of 80 bits.
The generated-code check now also elaborates the internal wiring with ignored
IP implementations and treats any compiler warning as a failed contract.
Three warnings overwrite `submodules/plain_files.txt`, an auxiliary source list
shared by generated components. All 152 QIP-referenced files exist. QIP directly
lists the Native PHY, reset controller and reset-counter SystemVerilog files;
the final auxiliary list is not a complete inventory of all components.
These warnings remain recorded for fitter/build review; generation is not fit
or timing evidence. Do not associate this IP recipe with any earlier SOF.

Paired Icarus/Verilator targets (host-only):

| Target | Checked behavior |
| --- | --- |
| `prbs31-parallel-sim` | Independent serial reference; 40 phases × two polarities; generator pause; isolated error counts once; burst loss/reacquisition; DC/noise rejection; disable/reset |
| `clock-domain-snapshot-sim` | 100 coherent captures, busy rejection, source-clock timeout, late discard, fresh recovery, common reset while stopped, completed capture before source stops |
| `source-clock-monitor-sim` | Initial stopped-clock invalidity, exact steady window count, independent expiration/age, zero-frequency window, resume/reset |
| `qsfp-native-policy-sim` | Receive-only default, route/calibration refusal, one-lane arm, renewal/expiry, per-lane PLL and calibration faults, reconfiguration fault, short host reset, no automatic rearm, STOP |
| `qsfp-lane-diagnostics-sim` | Composed raw-word loopback, single-bit corruption, inversion, retained counters, independent RX stall and healthy TX, timeout/late discard/resume |

The lane test is a clocked parallel-stream model, not serial PMA/CDR simulation,
and does not prove the actual hardware bit order or polarity. The service tests and lane targets are included in ordinary `make check`;
frontend packing additionally runs with native IP generation. No hardware
programming is involved.

## Combined integration in progress

The source now exposes a board-clock-domain native peripheral through the
PCIe BAR0 interconnect, at `0x1000`. Clock/reset bridges are required; a first
direct-export attempt failed generation and is retained in
`build/catapult-diag.z9rSj7/platform-generation.log`. The corrected Gen2
system is `build/pcie-x1.GubuEw/`; its generated command/response clock crossers
are present. Shared discovery is experimental ABI 0.9, an 8-KiB address space
with disjoint interface-0.3 QSFP capabilities. The legacy consuming/reset-held
mailboxes stay disabled in this mode. ABI 0.7/0.8 behavior is preserved.

Full-interface CMU attempt: `build/catapult-native-full.mlfcvxkw/`, source snapshot
and direct compiler/QIP-input hashes in `before-compile-inputs.json`. It uses
Gen2 PCIe, existing DDR services and native lanes, with TX permission mask
`0x0f` for the community-supported first source group. This mask is permission
only: **every TX starts reset and requires a separate bounded arm command**.
No physical routing claim follows from fitting. The failed simplified build's
logs/source snapshot remain in `build/catapult-diag.z9rSj7/`.

The new Qsys crossers overwrite several common generated vendor files. Paired
simulation of the **final generated** reset controller/synchronizer confirms
RAM clock-enable gating precedes calibration-CPU reset and release recovers.
Vendor width/initial-assignment warnings remain logged. That attempt passed synthesis but failed placement at a CMU PLL/CDR
reference mux: all candidate receiver channel PLLs were occupied. Its 656
direct compiler/QIP input hashes were unchanged throughout compilation.
The vendor handbook explains that a channel PLL serves either CMU TX or RX CDR;
the next recipe explicitly selects dedicated ATX TX PLLs with common powerdown.
Full fit, timing/clock/reset review and physical tests remain outstanding.
The independent host-tool/decoder work passed while this fit was running.

`make native-qsfp-tool` builds a separate native 32-bit MMIO library.
`scripts/native-qsfp.py` defaults to a no-device plan; explicit actions verify
ABI/profile, scope the sole unbound endpoint/root, require BME off and exact
MSE restoration. C restricts reads to documented safe windows, excluding the
DDR map-probe operation. It permits only RXST/STOP/ARM-mask/SNAP-mask at
`0x1010`. Receive/TX trials stop their own activity on completion/interruption,
record a flushed stage journal, skip still-owned late requests, and distinguish
historical validity from freshness. Eleven fake-sysfs/protocol tests pass.
No host test or ordinary build programs the FPGA.

## Integration and physical acceptance still open

1. Validate the implemented ABI 0.9 discovery and native service on the FPGA:
   explicit raw-stream mode, command validation, bounded permission and coherent
   per-lane results. Source/host fixtures already cover these interfaces;
   physical acceptance and a reusable reset/session identity remain open.
2. Combine with PCIe/DDR and temperature, fit, inspect all clock/reset/CDC paths
   and warnings, and verify physical pin assignments. Non-bonded PLL resource
   use and cross-bank reference routing are unproven until fitter evidence.
3. Review a volatile-only trial with a known recovery artifact. Begin receive
   and PLL observation with every TX reset asserted; no unknown GPIO/I2C drive.
4. Arm only a reviewed lane for a bounded interval, identify the receiving lane
   and polarity through the DAC, repeat deliberately, then qualify simultaneous
   paths and BER with counted locked bits and excluded reacquisition intervals.
5. Measure performance/errors and fault recovery before claiming a usable link.
   Module management, physical cage labels, Ethernet framing/PCS/MAC, packet
   integration and application APIs remain separate acceptance work.

No flash, EEPROM, UART/FTDI or undocumented cage-control path is modified.

## Primary vendor review

- [Stratix V serializer](https://docs.altera.com/r/docs/683779/current/stratix-v-device-handbook-volume-2-transceivers/transmitter-serializer)
  specifies LSB-first serialization by default. This supports the source's
  serial-bit-zero-first convention; our card's data path is not yet measured.
- [Reset-affected blocks](https://www.intel.com/content/www/us/en/docs/programmable/683779/current/transceiver-blocks-affected-by-the-reset.html)
  lists TX clock division, serializer and output buffer under analog reset.
  Electrical pin behavior on this card remains unmeasured.
- [Native PHY guide](https://cdrdv2-public.intel.com/654671/ug-01080-1_8.pdf)
  describes parallel clocks and raw-PMA data/reset ports. Its indexed extracts
  support the configuration review; a full PDF download was unavailable.

External source inventory: `../<corpus>/docs/qsfp-native-20261018/`.

[Vendor input-reference clocking](https://docs.altera.com/r/docs/683779/current/stratix-v-device-handbook-volume-2-transceivers/input-reference-clocking)
explains channel PLL CMU/CDR roles and separate ATX clock synthesis. This supports
the ATX correction; placement on the fixed card pins still requires a fitter pass.

## First native trial preparation

`build/native-qsfp-trial.yaxe1n60/` freezes the current native host scripts,
ordered MMIO library, receive-only runner and known ABI 0.7 rollback SOF with
hashes. Its review is **pending**, so both default invocation and an explicit
execution attempt reject before device access. The procedure will scope the
sole-child root, keep BME off, use the safe shared health word during native
startup, observe RX only, STOP, and restore the known baseline/host policy.
It contains no TX-arm, DMA, flash or EEPROM operation. A completed pin/timing/
coverage review and exact candidate hash are required before execution.
Fourteen host tests pass with health-word reporting and a lease-bounded
acquisition wait before counted TX trials; the full portable suite also passes
in `build/native-preflight-host-final-make-check-20261018.log`.

## Boundary fit rejection and regional-clock refit

The boundary-register build finished in 31m35s with all 657 compiler input hashes
unchanged, including after both queued reports. Its 203 design locations match;
the 15 additional dedicated configuration/JTAG pins are unchanged from its
parent fit. It uses 31,452 ALMs and 50,910 registers. Timing still fails:

| Corner | Setup ns | Hold ns | Recovery ns | Removal ns |
| --- | --- | --- | --- | --- |
| 0 | -2.249 | +0.097 | +0.661 | +0.154 |
| 1 | -1.636 | +0.054 | +1.119 | +0.182 |
| 2 | -0.568 | +0.017 | +1.370 | +0.077 |
| 3 | -0.196 | -0.016 | +1.517 | +0.101 |

The worst setup is lane 4 RX boundary bit 31 → checker `good_run[0]`:
3.860-ns relationship, -0.429-ns clock skew, 5.775-ns data delay. The first
interconnect consumes 2.877 ns. The small fast-corner hold failure is an
`expected[11]` → `expected[23]~DUPLICATE` checker path. The slow-corner hold
improvement alone did not establish complete hold closure. The new SOF remains
ineligible and has not been loaded. Raw snapshot/request/response maxima are
3.556/8.429/6.824 ns; the DDR response again misses the extra 6-ns margin goal.

The fitter lists all eight native RX `clkdivrx[0]` nets as **non-global**,
with fan-outs 578..597. Regional-clock routing is a targeted next experiment,
not a confirmed cure. The [Stratix V interface-clocking handbook](https://docs.altera.com/r/docs/683779/current/stratix-v-device-handbook-volume-2-transceivers/fpga-fabric-transceiver-interface-clocking)
identifies the supported core clock-network choices for this interface.

The authoritative native project emitter now assigns those eight RX output
nets to regional clocks, scoped to the native PHY hierarchy, and selects
standard fitter effort. Its actual post-map check requires all eight nets,
that exact assignment and standard effort. New project
`build/catapult-native-regional.864qmwz9/` inherits the complete synthesis DB
and byte-identical RTL. It freezes 657 compiler inputs, with sources copied so
relative database paths resolve. The first relocation preflight and its
warnings remain preserved; the final clean preflight passes with no source-file
change warnings, 48 health entries and eight clock-net matches. A detached
fit/assembly/STA/four-corner/bundle flow was launched. No IP generation or synthesis
was repeated. The read-only temperature-register work is outside these inputs.

## Ignored clock hint and explicit clock controls

The regional-hint flow completed, with all 657 compiler inputs unchanged, but
failed acceptance: setup minima by corner were -1.330/-0.843/+0.269/+0.354 ns;
hold -0.370/-0.352/-0.330/-0.335 ns; removal minimum -0.006 ns. Its fitter
Ignored Assignments table explicitly lists the native RX GLOBAL_SIGNAL hint.
The eight matching post-map net names and stored assignment value did not prove
that a physical regional network was used. This image was never loaded.
The exact reason Quartus ignored the hint remains unproven.

The frontend now places an `altclkctrl` (`Regional Clock`, constant enable,
one input, no logic implementation) on each native RX word clock. TX clocking
is unchanged. This uses the installed Quartus 25.1 library without modifying
vendor source. An exact-part minimal MAP/`quartus_fit --plan` probe placed one
such buffer on CLKCTRL_R5. This is compiler evidence, not card measurement.
Paired frontend simulation checks all eight clock connections with distinct
clock tags through an explicitly test-only ideal clock-control model.

Fresh project `build/catapult-native-clockbuf.z73oay6f/` freezes 661 compiler
inputs, including the clock-control library inputs. MAP completed in 400 s;
post-map preflight in 50 s confirms eight `stratixv_clkena` cells and complete
native constraints; clock planning completed in 149 s. No inputs changed.
The completed plan assigns 492 loads per lane to these regional resources:

| Lane | Resource |
| --- | --- |
| 0 | CLKCTRL_R38 |
| 1 | CLKCTRL_R4 |
| 2 | CLKCTRL_R89 |
| 3 | CLKCTRL_R47 |
| 4 | CLKCTRL_R45 |
| 5 | CLKCTRL_R60 |
| 6 | CLKCTRL_R18 |
| 7 | CLKCTRL_R30 |

Full fit/assembly/STA/four-corner/raw-bundle review is now running. The clock
plan does not establish routed timing or eligibility to load. Existing DDR PLL
reset/compensation and board-clock routing warnings remain review items.

`check-native-clock-plan.py` now rejects incomplete or errored plans, missing,
duplicate or unused native lanes, nonregional routing and shared resources.
The native build path runs MAP, post-map preflight, clock plan and this guard
before full fitting, assembly and STA. Post-map preflight must precede `--plan`:
after that fitter stage, TimeQuest ignores `-post_map` and expects a complete
fit. All these operations are non-programming. Full portable checks with the
new clock primitives passed in
`build/native-clockbuf-final-make-check-20261018.log`; subsequent clock-plan
guard/build-flow checks are recorded separately when completed.

The final clock-plan/temperature guard build flow passes the full portable
suite in `build/temperature-guards-final-make-check-20261018.log`. The pending
receive-only trial now flushes its stage journal durably and captures kernel
logs before/after for PCIe/host recovery evidence. Its hashes were refreshed;
default and pending-review execution still reject before hardware access.
No native SOF has been loaded.

## Explicit clock-buffer routed result — rejected

**CONFIRMED compiler evidence, not card measurement:** all full compile and
report stages finished successfully, but routed timing failed. Fitting took
2,288 s; all 661 compiler-input hashes remained unchanged. SOF SHA256
`5aac67ed61ed3db4cae33d2a3714d6ba1294525fdcdaaf710d6eb05b6e99f4f9`
is **ineligible** and was never loaded. The bounded trial review now rejects it.

| Corner | Setup ns | Hold ns | Recovery ns | Removal ns |
| --- | --- | --- | --- | --- |
| 0 | -0.792 | +0.089 | +0.857 | +0.174 |
| 1 | -0.080 | +0.011 | +1.102 | +0.172 |
| 2 | +0.272 | +0.023 | +1.372 | +0.091 |
| 3 | +0.354 | -0.060 | +1.512 | +0.102 |

Worst setup is lane 7 PMA deserializer to `rx_boundary_data[6]`:
3.860-ns relationship, +3.967-ns skew, 8.694-ns data delay. Worst hold
is lane 5 PMA to boundary bit 24: +4.187-ns skew, 4.252-ns data delay.
Explicit RCLK allocation is real, but does not solve PMA/fabric phase alignment.
Raw native/request/response bundles are 2.198/7.310/6.800 ns; the extra
6-ns DDR-response margin remains unmet. Resources: 31,915 ALMs, 50,602
registers, 259 RAM blocks, one DSP and 203 pins. Timing coverage also remains
incomplete; compiler stage exit zero does not establish timing acceptance.

The [vendor PMA-direct handbook](https://docs.altera.com/r/docs/683779/current/stratix-v-device-handbook-volume-2-transceivers/pma-direct-supported-features)
explicitly supports 80-bit width and requires fabric phase compensation.
Installed `altera_xcvr_native_phy/sv/tcl/parameters.tcl` lists 80 as legal
and derives eight 10-bit words. An isolated exact-part 80-bit generation/
receive-boundary fit is the next test, before changing the full platform.
At unchanged 10.3125-Gbps line rate, the nominal word clock is 128.90625 MHz;
whether this closes both setup and hold remains **UNVERIFIED**. Independent
whole-card temperature integration has passed combined synthesis/clock planning;
its routed fit and first physical sample remain separate acceptance work.

The width experiment is `build/native-width80-57h7jdm4/`: exact-part generation
passes with both generated PHY instances explicitly reporting `pma_width(80)`
and unchanged line/refclock rates. The isolated top preserves all 640 RX
boundary registers and reduces their contents into eight registered digest
outputs, uses the same eight RCLK controls and exact physical RX/TX/refclock
assignments, and deliberately has no assembler/programming stage. Its TX input
is constant zero and TX reset requests asserted; unconnected serializer-clock
warnings are specific to that simplified probe and prevent any transmit-path
qualification claim. Scope is receive-boundary timing only. Maintained PRBS
checker tests now explicitly cover width 80 alongside the existing widths;
paired simulators pass in `build/native-width80-57h7jdm4/prbs80-sim.log`.

The rejected full-build input archive and timing reports are preserved at
`<archive>`.
Its 661 input hashes were rechecked before archiving; the rejected SOF remains
only in its original build directory. `SHA256SUMS` covers the archive files.

## Isolated 80-bit receive boundary — passes scoped timing

MAP/fit/report completed in 55/142/15 s. All 640 preserved RX boundary bits
were included in the timing endpoint collection, across eight physically
assigned PMAs and eight distinct RCLKs (81 loads per lane).

| Corner | RX boundary setup ns | RX boundary hold ns |
| --- | --- | --- |
| 0 | +2.020 | +0.431 |
| 1 | +3.070 | +0.190 |
| 2 | +3.715 | +0.186 |
| 3 | +4.185 | +0.096 |

This establishes only isolated receive-boundary timing. Unamended whole-probe
reports still fail (setup -1.595 ns, hold -0.298 ns) on vendor PMA testbus
crossings; the probe intentionally did not apply the composite's separately
reviewed testbus supplement. Coverage reports zero generated/multiple-clock
issues and seven unclocked internal JTAG registers. TX was simplified and
unqualified. No assembler, SOF, serial traffic or hardware test occurred.
All 156 recorded generated/library inputs stayed unchanged. TimeQuest appended
only `LAST_QUARTUS_VERSION` to QSF on project close; stripping that exact suffix
recovers the original hash. `receive-boundary-result.json` records the scope,
original failures and metadata annotation rather than claiming a clean input
hash incorrectly. The first disposable tagged test had an over-wide literal;
the corrected tagged frontend passes both simulators and checks all high/low
bits of all eight 80-bit words.

Current maintained native source now uses 80 active bits per lane throughout
PHY, boundary, generator/checker and discovery. The reusable lane block retains
a parameterized 40-bit default for existing standalone clients. Isolated
80-bit composed service tests pass both simulators for discovery, receive-only
startup, polarity/counters, timeout/late/freshness, host reset, lease and STOP.
Fresh native generation and tagged wiring validation pass from isolated source
`build/native-platform80-source-g1i4sowv/`; all sixteen host tests pass for
40/80-bit profile acceptance and unsupported-width rejection. Full-platform
80-bit timing and any card result remain **UNVERIFIED**.

The complete portable suite for the preceding 40-bit source plus new 80-bit
checker case passed in `build/native-width80-57h7jdm4/make-check.log` before
these nine files were promoted. A fresh full suite is required for the promoted
80-bit platform; those earlier passes are not represented as its validation.

The isolated receiver evidence archive is
`<archive>`.
Fresh combined native80/temperature generation now passes in
`build/catapult-native80-temperature-co1qaogm/`, project under
`source/build/catapult-diag.rSCwbT/`. The initial snapshot omitted the test-only
clock model and generation stopped before synthesis; its failed output is
preserved. The retry adds the missing test dependencies in an explicit source
epoch and passes all generation/pin checks. The compile-input enumerator's
first attempt also stopped before synthesis because it traversed unused
historical QSF targets. The corrected enumerator starts from the actual emitted
QSF and follows only its referenced QIPs, while retaining a conservative hash
superset of owned/generated source. Full synthesis/clock-plan/fit/report flow
is now running against that frozen snapshot, with eight workers and no hardware
actions. The earlier reviewed preload shim is copied byte-for-byte.

The promoted 80-bit platform passes the complete portable suite in
`build/native-platform80-source-g1i4sowv/promoted-make-check.log`. Subsequent
ABI10 host-transport changes have their own ongoing full suite and do not
change the frozen combined compiler inputs. Pending procedure
`build/native80-temperature-trial-5avse6wy/` uses matching frozen host code,
requires ABI10/80-bit/16-KiB identity and exact reviewed image/helper hashes,
adds read-only TMP1 captures before and after receive-only observation, and
retains unconditional ABI07 rollback. Default and pending-review execution
both reject before hardware access. No candidate SOF has been copied there,
and the procedure is not eligible to run.

Fresh combined native80/temperature synthesis passes in 411.1 s, native
preflight in 53.5 s, temperature preflight in 54.5 s and clock plan in 163.9 s.
All 1,166 conservative compiler/source/vendor input hashes remain unchanged.
Eight RX RCLKs each have 532 loads: lanes 0..7 use
R31/R0/R37/R80/R34/R10/R24/R55 respectively. ADC uses GCLK0 with 278 loads;
the completed plan report was copied before full-fit completion, with a hashed
`temperature-clock-plan-review.json`. Full fit is in physical optimization;
no routed-timing eligibility is established. The final maintained host/source
suite now passes in
`build/native10-host-zi3y5al3/independent-temperature-make-check.log`.

## Combined native80/temperature routed review — bounded trial eligible

All compile/report stages pass; fitting takes 1,195.6 s (routing 216 s).
All 1,166 input hashes remain unchanged. Resources: 33,798 ALMs (20%), 52,177
registers, 259 RAM blocks, two DSPs and 203 assigned pins; every pin matches.
Eight distinct final RX RCLKs remain allocated and ADC uses GCLK0.

| Corner | Setup | Hold | Recovery | Removal | RX setup | RX hold |
| --- | --- | --- | --- | --- | --- | --- |
| 0 | +0.006 | +0.090 | +0.513 | +0.159 | +1.796 | +0.639 |
| 1 | +0.250 | +0.076 | +0.812 | +0.186 | +2.654 | +0.249 |
| 2 | +0.272 | +0.029 | +1.084 | +0.082 | +3.496 | +0.371 |
| 3 | +0.354 | +0.027 | +1.259 | +0.102 | +3.831 | +0.164 |

All numbers are ns. Worst setup is DDR startup self-test `word_q[0]` to
`word_q[2]`, not the PMA boundary. Raw native/request/response maxima are
1.934/7.247/7.311 ns; temperature publication is 1.588 ns against 24 ns.
The DDR response still misses the extra 6-ns routing goal. No SDC exception
was loosened. DMA is excluded from this trial and ABI10 DMA helpers remain
rejected. Ownership triage places clock issues in vendor PCIe HIP (1 missing
generated clock, 1,972 no-clock and 211 multi-clock nodes), vendor DDR EMIF
(180 no-clock/3,168 multi-clock), and seven internal JTAG nodes. No added
native/temperature application node appears in those categories. This is not
coverage closure or production qualification. The known PERST I/O assignment,
DDR PLL compensation, input clock routing, vendor OE/SDC and bonded-MIF
warnings remain recorded. A first report-reader attempt failed on a Latin-1
degree symbol; the byte-preserving reader and final checks pass. The custom
temperature table's literal backslash delimiters are parsed as recorded.

Exact SOF SHA256:
`d159894482938617421cb1a48318b6fe7ef7a051c6fc189dcd679de137ef095e`.
The complete input/report/SOF/rollback/host archive is
`<archive>`;
its checksums pass. `bounded-lab-load-review.json` admits only a volatile
receive-only/temperature procedure with rollback, and explicitly excludes
production signoff, TX arming, DMA and persistent programming. The trial now
also reads temperature immediately after enumeration, independent of DDR
readiness, so an unrelated startup failure cannot hide that diagnostic.
Hardware results are still pending at this record's creation.

## First on-card native RX and temperature trial — completed, restored

**CONFIRMED:** candidate d1598944...ef095e negotiated Gen2 x1 with a Linux
assigned 16-KiB BAR0. Temperature read independently while DDR startup was
still pending: raw 159 / 31 C / sequence 2. Before RX: raw162 / 34 C / seq59;
after STOP and the bounded refresh wait: raw162 / 34 C / seq60. All captures
were valid, clock-live and without conversion/capture timeout. Specified
characterized accuracy remains +/-8 C; no power measurement was made.

DDR startup qualified after 54 status captures. All eight native RX snapshots
were valid without timeout, and all eight RX clock monitors were live.
PLL-lock flags were set on every logical lane. Lanes 1,3,5,6,7 reported
receive-ready/data-lock; lanes 0,2,4 remained in vendor digital reset. RX
window estimates ranged about 67.1–141.4 MHz during acquisition with all TX
held reset. These flags/estimates do not prove a stable serial rate, known
reference-clock value, DAC mapping or link. No PRBS pattern was detected, as
expected without a driven pattern source. The board monitor clock estimate
was 124,999,419.99 Hz relative to host read windows, without external calibration.

STOP quiesced RX/TX; the same ABI07 rollback image restored Gen1 x1, READY,
three bad pages / 1,048,573 usable, allocation ID zero and an invalid owned-page
window. Command zero, root policy auto, Adaptec owner and RAID mount passed.
Saved kernel delta has expected FPGA BAR/rescan messages and no new AER/RAID
fault. Exact sources, helpers, SOFs and logs are archived at
`<archive>`;
checkpoint (internal record, not published). No TX,
DMA, EEPROM or configuration-flash write occurred. Next qualify the enabled
TX boundary and perform a separately reviewed short single-lane DAC pattern
sequence on the same image; no Quartus rebuild is needed for lanes 0..3.

## First driven DAC data-path trial — four forward lanes pass

The same immutable image passed a separately reviewed procedure: four
one-lane-at-a-time TX masks 1/2/4/8, each with a 0.4-s counted interval under
the one-second lease, all RX lanes captured, STOP after every case, and
unconditional ABI07 rollback. A temporary valid-temperature limit below 60 C
bounded this lab procedure; production thermal policy is still open.
Focused enabled-TX boundary timing also passes all corners: setup minima
3.231/3.497/4.263/4.427 ns, hold 1.242/1.251/0.844/0.813 ns. Both generated
PHY instances tie `rx_seriallpbken` to zero; these are external DAC paths.

| TX logical lane | RX logical lane | Checked bits | Bit errors | Lost-lock delta |
| --- | --- | --- | --- | --- |
| 0 | 4 | 4,205,115,360 | 0 | 0 |
| 1 | 5 | 4,204,302,880 | 0 | 0 |
| 2 | 6 | 4,204,933,280 | 0 | 0 |
| 3 | 7 | 4,204,486,400 | 0 | 0 |

**CONFIRMED on-card:** all endpoints detected PRBS31 at both interval samples,
with consistent normal effective polarity. Counted rates are approximately
10.312544 Gbit/s using the nominal 125-MHz monitor scale, not an externally
calibrated line-rate instrument. Total checked 16,818,837,920 bits; zero bit
errors and zero counted lost-lock events. No simultaneous aggregate-rate,
long-duration BER, reverse direction or Ethernet claim follows from this.
Logical group0 TX connects to logical group1 RX with lane order preserved;
physical left/right connector labels remain unmeasured.

TX permission was active at both samples, each STOP quiesced, the candidate
stayed Gen2 x1 and temperature remained valid at 34 C. Rollback verified the
same ABI07 Gen1 x1 baseline, three bad pages/1,048,573 usable, fresh ID zero,
PCI command zero, root auto and Adaptec/mount. Kernel delta has no new
AER/RAID fault. Exact helper/image/log evidence:
`<archive>`;
checkpoint (internal record, not published). No DMA or persistent
writes occurred. TX4..7 remain prohibited by compiled mask0x0f, so widening
that mask in a fresh build is required for the opposite direction.

The prior +0.006-ns setup path runs from self-test `word_q[0]` through
`Mult0~mac` (DSP_X52_Y80) and the readback-comparison/counter feedback to
`word_q[2]`; raw data delay is 4.857 ns. For its fixed six-bit index,
`index * 0x00010101` is exactly three non-overlapping byte copies. The next
owned RTL uses that explicit wiring, preserving the pattern without a DSP
feedback path. The composed test now checks every accepted 32-bit write lane
against the original arithmetic reference, rather than only comparing the
self-test against data that it wrote itself. Paired tests and full portable
validation precede the next all-eight-TX compiler epoch.

## All-eight-TX seed 2: rejected, no hardware load

`build/catapult-native80-alltx-zhbzro4h/` completed MAP, both preflights,
clock planning, FIT, ASM, STA, coverage and bundle reports with all recorded
inputs unchanged. SOF SHA256:
`20fa63b6a1ca15a6fe0acd1b740ec19e4a6d362d567ceb05fbeb368537647d05`.
The DDR pattern wiring removes the extra DSP (two -> one). Worst setup
improves from +0.006 to +0.108 ns and now belongs to PCIe DMA control feedback.
Portable `SIM_JOBS=8 make check` passes in
`build/ddr-pattern-wiring-4jzmqe5s/make-check.log`.

| Corner | Setup | Hold | Recovery | Removal |
| --- | ---: | ---: | ---: | ---: |
| 0 | +0.108 | +0.080 | +0.318 | +0.177 |
| 1 | +0.314 | +0.076 | +0.659 | +0.168 |
| 2 | +0.272 | **-0.012** | +1.012 | +0.076 |
| 3 | +0.354 | **-0.001** | +1.177 | +0.095 |

Both negative hold paths run from vendor DDR JTAG `scan_length[5]` to
`valid_write_data_length_byte_counter[13]~DUPLICATE`, on
`altera_reserved_tck`; this is not an asynchronous crossing to exclude.
This image is **REJECTED and never loaded**. All-path hold optimization and
multi-corner timing were already enabled. A fresh seed-3 refit at
`build/catapult-native80-alltx-seed3-m3j1kf5w/` reuses the exact unchanged
mapped logic and original immutable source/vendor inputs. The copied mapped
database hashes and prior successful stages are recorded in
`mapped-database-provenance.json`; only placement seed changes. Constraints
are not relaxed, and every final fit/assembly/timing report must be regenerated.

The pending eleven-case hardware plan covers eight individual transmitters,
then masks 0x0f, 0xf0 and 0xff for simultaneous traffic. Its independent,
offline evidence evaluator accepts the four measured forward captures and
rejects 40 corrupted variants. This prepares a later bounded trial; it does
not grant hardware eligibility or establish reverse/full-duplex operation.

## Seed 3 routed candidate and preflight recovery

Seed-only refit `build/catapult-native80-alltx-seed3-m3j1kf5w/` completed
all stages with 1,015 recorded inputs unchanged. Exact SOF SHA256:
`115c2112540cd95ad44e4ad9ad059d22027af2b30768941686c9637cac9d81bc`.
Four-corner setup/hold/recovery/removal slack, ns:

| Corner | Setup | Hold | Recovery | Removal |
| --- | ---: | ---: | ---: | ---: |
| 0 | +0.144 | +0.096 | +0.624 | +0.091 |
| 1 | +0.290 | +0.076 | +0.898 | +0.129 |
| 2 | +0.272 | +0.015 | +1.214 | +0.029 |
| 3 | +0.354 | +0.026 | +1.362 | +0.058 |

All 203 assigned pins match. Eight RX RCLKs remain distinct; ADC is on
GCLK1 with 278 loads (the prior image used GCLK0). RX boundary minima are
+2.767/+0.135 ns setup/hold; all 640 TX logical bits exist with minima
+3.876/+0.800 ns. Native and temperature raw bundle maxima are 2.367 and
1.752 ns against 24 ns. DDR request/response are 7.518/6.661 ns, below the
8-ns protocol window but above the extra 6-ns margin goal; DMA remains
excluded. Coverage ownership matches the previous candidate exactly, with no
unclassified application nodes; this does not close vendor coverage.
Resources: 33,744 ALMs, 52,328 registers, 259 RAM blocks, one DSP. Both
internal serial-loopback inputs remain zero. The copied mapped database
reports historical relative source metadata as changed; actual QSF/QIP source
references are absolute/frozen, and all owned-source and compiler-input bytes
match their precompile manifests. The exact reports and reviewed procedure
were archived and hash-verified before any candidate load at
`<archive>`.

The first trial (`build/native80-alltx-trial-pending-cu8mt01h/`) stopped
before removing/programming anything: baseline config reads returned all ones.
Root 00:03.0 reported width zero/DL inactive while Linux retained the cached
1172:0001 endpoint. JTAG and Adaptec/RAID remained available. Its `restored`
flag merely indicates no load occurred and policy cleanup completed; it does
NOT establish baseline endpoint readiness. Separate recovery at
`build/baseline-link-recovery-lb8hazmr/` removed the dead unbound entry without
BAR access, isolated only its sole-child root link, loaded the exact ABI07
SOF, reenabled/rescanned and verified READY with three bad pages, 1,048,573
usable pages, fresh allocation ID and PCI command zero. Root auto policy and
RAID mount were preserved. Cause/time of the preceding link loss are UNKNOWN;
it cannot be attributed to the unprogrammed candidate. A fresh trial directory
`build/native80-alltx-trial-yut3l84j/` preserves the failed preflight separately.

## Bidirectional and concurrent DAC trial: all eleven cases pass

**CONFIRMED on our card:** exact seed-3 SOF above, Gen2 x1, no DMA.
The trial `build/native80-alltx-trial-yut3l84j/` qualified startup and passed
all eight single-transmitter tests, then 0x0f, 0xf0 and 0xff concurrent masks.
All intervals observed live TX permission at both samples, coherent/fresh
receiver results, PRBS lock at both endpoints, consistent non-inverted effective
polarity, zero error delta and zero lost-lock delta. Every case STOP check
passed. Both generated internal serial-loopback inputs were disabled.

| TX case | Expected RX | Counted bits | Errors / lost locks |
| --- | --- | ---: | --- |
| 0 | 4 | 4,201,456,880 | 0 / 0 |
| 1 | 5 | 4,204,085,280 | 0 / 0 |
| 2 | 6 | 4,205,747,440 | 0 / 0 |
| 3 | 7 | 4,196,432,560 | 0 / 0 |
| 4 | 0 | 4,206,112,400 | 0 / 0 |
| 5 | 1 | 4,221,221,760 | 0 / 0 |
| 6 | 2 | 4,203,291,840 | 0 / 0 |
| 7 | 3 | 4,197,350,960 | 0 / 0 |
| 0..3 concurrent | 4..7 | 16,788,174,720 | 0 / 0 |
| 4..7 concurrent | 0..3 | 16,774,254,400 | 0 / 0 |
| All eight concurrent | All eight | 33,605,428,720 | 0 / 0 |

Total **100,803,556,960 checked bits**. Approximate counted rate per lane is
10.3125 Gbit/s; four-lane direction 41.25 Gbit/s, simultaneous two-direction
sum 82.50 Gbit/s. These are raw counted-bit estimates using nominal board-clock
scaling, NOT Ethernet payload throughput or externally calibrated frequencies.
Intervals are approximately 0.4 s each, not long BER qualification. They prove
the measured logical path pairs across the attached DAC; physical left/right
cage labels remain UNKNOWN. The 100G-labelled passive DAC demonstrably carries
this card's tested lower-rate raw streams in both directions.

Die readings were valid at 31 C on enumeration, 34–35 C before the TX cases,
and 35 C after STOP with continued refresh and zero sensor timeouts. Sensor
specified accuracy remains +/-8 C; no power measurement or production thermal
policy is implied. Candidate link remained Gen2 x1. Baseline restoration and
host coexistence are recorded separately in the final trial result.

Rollback completed: ABI07 Gen1 x1 READY, two bad pages / 1,048,574 usable,
fresh allocation ID zero, invalid owned-page window, PCI command zero,
root auto policy and Adaptec/mount preserved. Earlier recovery scan had three
bad pages; retain per-start maps/counts rather than assuming permanence.
Kernel before/after prefix comparison produced `kernel-delta.log`: expected
candidate/baseline enumeration and BAR assignments, no new AER/RAID faults.
All procedure/evidence/recovery files were archived with verified hashes at
`<archive>`.
Maintained [checkpoint](checkpoints/2026-10-18-native80-alltx-dac.json).
