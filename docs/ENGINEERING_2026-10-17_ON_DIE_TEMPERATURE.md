# Independent on-die temperature path — 2026-10-17

**CONFIRMED from installed vendor IP and successful generation; UNVERIFIED on
our FPGA.** Quartus 25.1 includes `altera_temp_sense` for Stratix V. A fresh
Platform Designer system targeting `5SGSMD5K1F40C1` generated successfully
without a fit or hardware operation. The output instantiates exactly one
`stratixv_tsdblock`, with `clk`, `ce`, `clr`, eight-bit `tsdcalo` and
`tsdcaldone`. This requires no board I²C transaction or new external pin.

Inputs and generation logs are in `build/on-die-temperature-20261017/`;
the same directory is copied into the Gen2 composite checkpoint as
`on-die-temperature-generation/`. This experiment is separate from the
already-running composite build and is not present in its SOF.

Vendor sources inspected under `<quartus-install>/`:

- `ip/altera/altera_temp_sense/altera_temp_sense_hw.tcl`: supported families
  and input clock/divider restrictions.
- `ip/altera/altera_temp_sense/altera_temp_sense_hw_proc.tcl`: legacy
  Stratix V port selection and `alttemp_sense` clearbox generation.
- `quartus/libraries/megafunctions/xml_info/alttemp_sense_info.xml`:
  parameters and ports.

The example requests 62.5 MHz with internal divide-by-80, giving a nominal
0.78125-MHz sensor clock, below the vendor's 1-MHz ceiling. A future shell
can derive 62.5 MHz from the known 125-MHz board clock; it must constrain
that generated clock and verify reset/clock-enable timing. Do not feed the
125-MHz clock directly: the IP UI permits only 1–80 MHz and requires input
frequency no greater than the selected divider.

The static `altera_temp_sense.v` in the IP directory is an Arria 10 wrapper
using `twentynm_tsdblock`; do not copy it as a Stratix V implementation.
The generated exact-part wrapper is the relevant evidence. Vendor notices
remain intact in the archived generated files.

## Vendor protocol and units

The [Stratix V operating section](https://docs.altera.com/r/docs/683585/current/temperature-sensor-ip-core-user-guide/temperature-sensing-operation-for-arria-v-arria-v-gz-stratix-v-and-stratix-iv-devices)
specifies one conversion per clear/reset. Merely leaving clock enable asserted
does not refresh the reading. Clear must span at least one internal ADC clock
period, and completion must be observed before accepting data. Reset data is
`0xD5`, which also represents 85°C: neither that value nor a nonzero output
proves validity. Conversely, a completed 85°C sample must not be rejected just
because it equals the reset code.

The [Stratix V signal/mapping table](https://docs.altera.com/r/docs/683585/current/temperature-sensor-ip-core-user-guide/temperature-sensor-ip-core-signals)
maps `0x80` to 0°C, `0x9e` to 30°C, `0xd5` to 85°C, and `0xe4` to 100°C.
The corresponding arithmetic is unsigned raw code minus 128. Do not apply
the adjacent ten-bit `tempout` transfer function: that belongs to a different
family interface. The [Stratix V datasheet, table 34](https://docs.altera.com/api/khub/documents/VPnbG0Sn4u3otWW5NNQVJQ/content)
specifies ±8°C accuracy over −40 to 100°C, no offset calibration, conversion
under 100 ms, and 1-MHz/500-kHz sampling. Generation at 0.78125 MHz only
establishes IP parameter acceptance; choose a specified sampling rate for
hardware qualification. Board thermal thresholds need to account for accuracy.

Next acceptance is a newly completed sample with coherent host-visible raw
value, validity, sequence and age, invalidated on reset or stalled conversion.
Measure the actual card and compare against an independent plausible reference.
No calibrated temperature, thermal protection or power reading has been
established. External rail/current monitors and their low/low bus remain a
separate unresolved route; this does not measure board input power.

Vendor retrieval records are in external corpus
`docs/vendor-temperature-20261017/manifest.json`. The datasheet PDF was
downloaded unchanged. Direct HTML downloads returned only the site's JavaScript
shell; they are retained and labelled as such, not claimed to archive the
operating/signals content reviewed through web retrieval.


## Specified-rate generation follow-up — 2026-10-18

**CONFIRMED generation, still UNVERIFIED on hardware:** the authoritative
`hardware/platform/ip/create_on_die_temperature.tcl` now generates the exact
Stratix V part with a direct 1.0-MHz input and no internal clock division.
Fresh output is `build/temperature-1mhz.lzlOAr/`. The generated wrapper contains
one `stratixv_tsdblock`, `clock_divider_enable = "false"`, 8-bit data, `ce`,
`clr` and completion. Both Qsys creation and synthesis generation exited zero.
This removes the earlier 0.78125-MHz parameter experiment from the proposed
hardware configuration. No image was fit, loaded or changed by this step.

The IP permits only divide-by-40 or divide-by-80 when its divider is enabled;
62.5 MHz therefore cannot yield the documented 1-MHz/500-kHz rates through
that divider. A separately constrained direct 1-MHz source avoids that mismatch.
A future integration can derive 1 MHz from the measured 125-MHz board clock
with a divide-by-125 clock and explicit edge/duty constraints; this clock is
not yet implemented or timed. Do not connect the board clock directly to the IP.

The reusable sample service still needs clear held for an ADC period, observation
of completion low before accepting a new completion, coherent raw/valid/sequence
publication, conversion timeout and independent stale-data detection if the ADC
clock stops. Reset data `0xd5` remains invalid without completion, while a freshly
completed `0xd5` is a legitimate 85-degree code. This generation result is not a
temperature reading, a thermal-protection threshold or a board power measurement.


## Reusable acquisition controller — 2026-10-18

`hardware/platform/rtl/temperature_acquisition.sv` now implements the sample
lifecycle separately from the physical vendor primitive. **CONFIRMED in paired
Icarus/Verilator simulation, UNVERIFIED on the FPGA.** Both controller and TSD
are intended to use the same constrained 1-MHz clock. Defaults hold clear for
two periods, bound each conversion attempt at 200,000 periods, wait 1,000,000
periods after its result before refreshing, and expire old data after 2,000,000
periods. Thus defaults mean 2 us / 200 ms / 1 s / 2 s at the required clock.
These are design choices, not measured card timings.

The controller flushes completion synchronization after clear and must observe
completion low before accepting a high. Even a permanently high DONE present
at reset with a one-cycle clear cannot create a sample. The complete raw code,
valid bit, one-cycle update, wrapping sequence, saturating age and timeout count
are available to a later host-status mailbox. Timeout immediately invalidates
any old sample; a successful new conversion restores validity and clears the
current timeout flag while retaining the cumulative count. Prior good data may
remain valid during refresh only until its age limit. Reset invalidates the
session and asserts sensor clear.

Units are signed raw-minus-128 Celsius. `within_characterized_range` identifies
completed values in the documented -40..100 C accuracy range; it does not hide
an out-of-range hot reading or choose a thermal shutdown threshold. A completed
85 C sample is accepted despite sharing the reset code. The service drives only
sensor CE/clear and implements no I2C, board GPIO or global thermal-inhibit policy.

`make temperature-acquisition-sim` and ordinary `make check` run the paired
fixture. It covers reset-invalid data, completed 85 C, negative/boundary units,
stale expiry, stuck-high/missing completion, timeout recovery, one publication
per conversion and reset during refresh. It models sensor signals, not the
analog primitive. Integration still needs the physical 1-MHz clock and its
constraints, reset/CDC/host registers and an **independent destination-clock
staleness watchdog**: this source's age cannot advance when its clock stops.
No telemetry capability should be advertised ready until those pieces and a
physical reading pass. The current loaded/reviewed QSFP image contains none of
this new controller or sensor-generation work.

## Independent publication service — 2026-10-18

**CONFIRMED in paired Icarus/Verilator simulation; UNVERIFIED on hardware.**
`hardware/platform/rtl/temperature_service.sv` composes acquisition, a coherent
128-bit mailbox and an independent source-clock monitor. Its monitor-domain
outputs include raw/signed Celsius, validity, range, conversion sequence and
age, conversion timeout/history, clock age and mailbox/recovery state. No host
capability is advertised and no physical sensor or board clock is instantiated.

Defaults assume the required 1-MHz sensor clock and 125-MHz board clock. Polls
are spaced at least 10 ms; capture timeout and clock inactivity timeout are
1 ms. Published age starts at the captured source age multiplied by 125 plus
the full 1-ms capture allowance, then advances independently. This deliberately
overestimates age. Repeated captures of one conversion never refresh its age;
the monitor expires it at two seconds even if acquisition stops progressing.
Timeout/invalid source state invalidates the value on its next publication.
Clock loss independently invalidates it within the activity timeout.

After observed clock loss, the first coherent post-recovery capture establishes
a sequence floor. Only a subsequent new conversion can restore validity;
restarting the clock or receiving a late reply cannot resurrect the old sample.
A timeout retains mailbox ownership until its late acknowledgement, as in the
shared mailbox contract. Common reset invalidates both domains, including when
the source clock is stopped. Characterization range is separate from validity,
so a completed 101 C remains visible without implying specified accuracy.

`make temperature-service-sim` covers completed 85 C, negative and hot readings,
age through repeated polls, frozen source-valid state, mailbox timeout/late
acknowledgement, restart without reusing old data, independent stale expiry,
conversion timeout history and recovery, and reset with a stopped source clock.
Both simulators passed in `build/temperature-service.SEOYfd/`. Ordinary
`make check` includes this fixture; it does not access hardware.

`temperature_clock_divider.sv` now supplies the source-level divide-by-125:
a registered 1-MHz output at a nominal 125-MHz input, high for 63 input periods
(504 ns), low for 62 (496 ns). Both simulators verify the external waveform and
reset/restart. Reset can truncate a pulse, so consumers must remain reset until
their source-domain reset synchronizers release. Integration must route this
register output on a clock network and define its generated-clock waveform
using source edges `{1 127 251}`. No combinational clock gate is used. This is
waveform simulation, not clock-network placement or a measured clock.

The combined service/divider fixture passed again in
`build/temperature-service.AIoCl2/` and is part of the same host-only target.

Remaining integration: constrain and route the 1-MHz source, bound the held
128-bit bundle relative to the mailbox settling interval, constrain the exact
synchronizer/reset entries, allocate coherent host registers and then obtain a
physical reading. The running native-QSFP compile does not include this service.

## Physical frontend and clock-placement probe — 2026-10-18

`temperature_frontend.sv` connects the divider, publication service and the
unchanged generated exact-part `on_die_temperature` wrapper. Its outputs are
board-domain status; it consumes no external sensor/I2C/GPIO pin.
`constraints/temperature_service.sdc` defines the divide-by-125 waveform,
resolves mailbox/heartbeat entries, bounds the held bundle to 24 ns against
four extra board periods, and limits common-reset exceptions to source-domain
reset-release synchronizers. The caller must supply the registered common
board-reset source collection. Host/PERST is not a substitute for common reset.

**CONFIRMED software compilation/preflight, UNVERIFIED on hardware:** isolated
resource probe `build/temperature-physical.so8amq31/` targets the exact FPGA,
uses the existing board-clock pin M23/SSTL-135, and marks all 160 status outputs
virtual. Its frozen inputs and hashes are in `inputs.json`. Synthesis passes
with eight warnings (constant virtual outputs); actual post-map SDC preflight
passes with zero errors/warnings. TimeQuest reports a 1000-ns clock, rising at
0 and falling at 504 ns; generated-clock, no-clock, multiple-clock and input
delay issue counts are all zero. The 160 virtual status outputs have no external
output-delay contract; this probe is not a host-interface timing qualification.

Placement passed with zero errors/warnings: 427 ALMs, 626 registers, one DSP,
no RAM, one real input clock and 160 virtual outputs. The divider uses GCLK0
(`adc_clk`, FF_X53_Y85_N31); clock-network use is confirmed in the fitter report.
The original post-fit SDC guard then failed because physical optimization
duplicated `request_toggle`. Its source-count guard now recognizes that actual
`~DUPLICATE` alias while keeping one logical source and one first stage per role.
The original fitted files are preserved; analysis copy
`build/temperature-postfit-review.xqoez_fx/` records the inherited database hashes
and corrected analysis-only SDC identity in `review-inputs.json`.

All four-corner reports completed with zero tool errors/warnings. Worst slack
across the four corners is +2.912 ns setup, +0.022 ns hold, +3.827 ns recovery,
and +0.072 ns removal. The mailbox max-delay check has at least +18.772 ns slack
against 24 ns. Its slow/hot worst reported path has 1.771 ns data delay and
-3.387 ns clock skew. Post-fit generated-clock/no-clock/multiple-clock/input
coverage issue counts remain zero; output-delay coverage remains the 160
deliberately virtual status pins, so no external output interface is qualified.

This flow deliberately has no assembler or programming
stage, and it is independent of the combined native-QSFP fit. A placed probe
will establish neither a physical temperature reading nor integration into the
running card image. The full composite still needs host registers and the same
clock/CDC review after integration.

## Read-only register/host contract — 2026-10-18

The source-only `temperature_registers.sv` now accepts the frontend's coherent
board-domain outputs and exposes local TMP1 revision 1. Its raw code, signed
value and validity share one atomic word. Remaining fields report conversion
sequence, conservative age, historical timeout count and independent clock
status. Reads have no producer side effect; writes are ignored. No whole-card
address/capability has been assigned and no sensor reading is claimed.

Paired simulation passes (`build/temperature-registers-20261018.log`, fixture
`build/temperature-registers.vI1SB9/`), including reset-invalid 85°C data,
completed 85°C, a valid hot 101°C result, same-sequence invalidation, writes,
unaligned/reserved reads and reset during a request. Both simulators export a
real −40°C register capture that the new pure host decoder reads correctly.
Four independent host-protocol tests cover conversion/validity races, units,
descriptor/corruption rejection and bounded retries. This closes an offline
register/decoder contract gap; complete-platform integration, timing and a live
sample remain open. See [the local ABI](TEMPERATURE_ABI.md).

Source subset, paired captures and full-check log are archived with hashes at
`<archive>`. This is not a complete repository snapshot
or hardware image provenance; its manifest explicitly records that boundary.
