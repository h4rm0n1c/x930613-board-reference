# Optional whole-card temperature integration — 2026-10-18

**Offline evidence only; no temperature image has been loaded.** The live card
remains on the known ABI 0.7 recovery image. Earlier sensor-only physical timing
belongs to its archived sources, not automatically to this integration.

## Application interface and reset boundary

`temperature_peripheral.sv` composes the actual divide-by-125 frontend,
conversion lifecycle, coherent publication/watchdog and read-only TMP1
registers. The frontend and peripheral expose service timing parameters with
production defaults unchanged; stale/capture-allowance descriptors derive from
the same parameters as the producer. They consume no new external board pins.

`CATAPULT_TEMPERATURE=1` enables exact-part sensor generation and a separate
Qsys peripheral behind the PCIe BAR0 master. Its board reset is independent of
PERST. In native QSFP combinations, both services deliberately share the same
configuration-time board release; this avoids relying on duplicate reset shift
registers surviving synthesis independently. PCIe-domain capability validity
uses a two-stage synchronizer of local sample validity. It is advisory health,
not the coherent temperature result or a thermal shutdown signal.

Experimental ABI 0.10 declares 16 KiB and a type-5/interface-0.1 telemetry
record at `0x140`, window `0x00402000`: BAR0 `0x2000..0x203f`.
The native slave has a 12-bit local address and therefore decodes the entire
`0x1000..0x1fff` region. Its shorter logical capability windows do not free the
rest for another slave. The preliminary `0x1900`/8-KiB temperature draft was
superseded during source review before hardware use. The new address avoids
that overlap. Default builds and the frozen QSFP-only ABI 0.9 candidate remain
unchanged.

`capture_temperature(read32)` validates the header/directory before accessing
the sensor, then delegates to the existing bounded TMP1 capture. The caller
must supply ordered reads and exclude reset/concurrent ownership changes.
It has no hardware transport. Existing exact-image native/DMA lab helpers
continue to reject this new interface; neither bulk BAR reads nor the old DMA
profile is an acceptable substitute. Temperature validity, age, units and
out-of-characterization reporting follow [TMP1](TEMPERATURE_ABI.md).
Power telemetry and thermal policy remain unimplemented.

## Verification and generation

- `build/temperature-peripheral-final-20261018.log`: Icarus and Verilator pass
  composed positive/negative conversions, write immunity, timeout invalidation/
  history and reset. Both actual bus captures decode through the whole-card
  directory and local host function. The fixture shortens service intervals,
  keeps the physical 125:1 clock division and age ratio, and uses a test-only
  conversion handshake model, not an analog sensor model.
- Platform-control simulation checks ABI 0.10 discovery, valid-to-invalid
  transitions and coexistence with absent, reset-held and native QSFP modes.
  Pure host tests reject malformed directories before any sensor read.
- First real Qsys generation rejected `write` without `writedata`; the wrapper
  now accepts and ignores write data explicitly. Temperature-only composite
  `build/catapult-diag.PK7m9h/` then generated successfully. Its preliminary
  address draft is historical and not eligible for hardware.
- Review against the installed vendor `ep_g2x1.qsys` identified the existing
  schema warning: exports must precede module declarations. Both maintained
  emitters now preserve that order. The reordered real system loads and
  validates without the previous corrupt-input/schema warning in
  `build/temperature-schema-review.xit8yi2m/validation.log`.
- Combined native-plus-temperature generation completed in
  `build/temperature-native-integration.smwtuo19/retry1/`, using the corrected
  map and schema order, with generator hashes unchanged. The initial relocated
  preparation lacked the original sibling transceiver IP links/index; its
  failed logs are preserved in the parent. Restoring those build-local links
  and regenerating the local HIP index resolved library discovery. This is
  not a change to installed Quartus or its binaries.

## Synthesis and timing status

Preliminary temperature-only snapshot
`build/catapult-temperature-map.blmr5dnz/` synthesized in 347 s with its
conservative 688-file input inventory unchanged. Its post-map check caught an
unsupported TimeQuest `get_registers -regexp` flag. Quartus 25.1 uses Tcl glob
filters with special handling of bus notation here. Actual mapped-netlist
queries resolve raw `[0]` to one correct register; an escaped generic Tcl glob
resolves none. The maintained emitter uses raw bus notation and then asserts
the exact resolved name with Tcl `regexp`. The original failed logs/SDCs and
explicit constraint-only amendments are retained. The authoritative new
`check-temperature-postmap.tcl` passes on this synthesis database: complete
constraints, one 1-MHz ADC clock, one physical sensor and the checked validity
entry. See `preflight-raw-bus.log` (0 errors, 25 warnings). Existing vendor
empty-selector and DDR uncertainty warnings remain coverage-review items.
This superseded address draft will not be loaded.

Combined snapshot `build/catapult-native-temperature-map.di4lxfpz/` freezes
844 files (a conservative inventory including unused owned source). Fresh
synthesis passed in 428 s. Its first preflight stopped on the already-frozen
unsupported flag as expected; the original failure and input manifest remain.
The recorded constraint-only correction creates a new input epoch in
`before-clock-plan-inputs.json`. Both strict post-map guards then pass in
55/56 s, and clock planning passes in 170 s. All 844 inputs in that epoch remain
unchanged. The plan allocates eight distinct RX regional clock controls and
the temperature ADC clock to GCLK0 with 278 loads. This is periphery/clock-plan
evidence, not complete routed timing or a card reading.

Generated PCIe RTL also explicitly selects BAR0 mask width 14 (16 KiB), compared
with 13 in the QSFP-only image. Both peripherals receive their independent
board-reset exports directly; the PCIe reset separately reaches the generated
interconnect. This structural evidence does not qualify reset-under-load
behavior. No full fit or SOF was produced for this combined snapshot.

Whole-card clock placement, four-corner routed timing/coverage, the generated
host-crossing reset behavior, an ordered transport and the first card reading
remain acceptance work. No flash/EEPROM write, external monitor-bus activity or
UART/FTDI configuration change occurred.

Both native and temperature composite build modes now run explicit synthesis,
their applicable strict post-map guards, then periphery/clock planning before
full fitting/assembly/STA. The native plan must additionally pass the eight-
regional-clock inventory guard. An ordinary build remains non-programming;
the reports still require routed timing/coverage and exact-image review.

Full `SIM_JOBS=8 make check` passes on the final maintained guard/build flow in
`build/temperature-guards-final-make-check-20261018.log`. The earlier
`native-clock-plan-flow-make-check-20261018.log` run was invalidated by editing
the running shell script; its permission-denied result is retained, and no
filesystem permissions were changed. Stable subsequent suites pass.

Archive: `<archive>`.
It contains the actual mapped input snapshot, both input epochs, explicit
amendment/failure records, guard/plan reports, portable tests and a separate
current-source subset. It contains no SOF and grants no hardware eligibility.

## Separate ordered host transport — source and fake-device evidence

The native lab host now accepts exact ABI09/8-KiB and ABI10/16-KiB profiles,
validates the optional TMP1 directory before peripheral access, and checks the
assigned BAR size against the header. General device admission adds only an
explicit opt-in to 16 KiB; default legacy readers do not broaden their aperture.
A separate fenced C API admits aligned read-only words `0x2000..0x203c` only
with a 16-KiB mapping. Native command/read allowlists are unchanged. The
`temperature` operation uses the existing atomic TMP1 decoder and emits no
native command, including STOP. It restores the exact PCI command on success
and decode errors and never enables BME.

Twenty-one native protocol/transport fake-device tests pass, including valid
25-C capture, invalid directory/flags, unsupported TMP1, short mappings, bad
addresses, ABI/BAR mismatch, old-image refusal and command/temperature
coexistence without telemetry writes. The legacy PCIe-reader test also passes.
Candidate source was developed under `build/native10-host-zi3y5al3/` while the
80-bit platform's preceding portable suite ran; four-file pre-promotion hashes
were checked. It is now maintained source and a fresh whole-suite check is
running. No hardware access or image qualification occurred. Existing DMA
helpers still reject ABI10; they have not been ported by this increment.

The 21-case native/temperature host transport also passed the full portable
suite in `build/native10-host-zi3y5al3/final-make-check.log`. A subsequent scoped
correction makes the temperature operation independent of QSFP presence:
it validates the ABI10 header/directory and captures TMP1 without native
inventory or uptime reads. The added fake-device case removes QSFP descriptors,
poisons the native window and forbids all native reads/writes. All 22 targeted
cases pass. Two-file promotion hashes were checked, and the pending trial's
frozen host/helper manifest was refreshed. A new complete portable check covers
this final source; no RTL/compiler input or hardware state changed.

Final maintained source passes `SIM_JOBS=8 make check` in
`build/native10-host-zi3y5al3/independent-temperature-make-check.log`, including
all 22 native/temperature host cases and the paired peripheral/service tests.
No compiler inputs changed during this host increment. The pending trial's
post-STOP temperature capture waits 1.3 s, beyond the one-second refresh plus
0.2-second conversion deadline, and records validity/sequence advancement
without treating unavailable telemetry as a physical pass.

## First physical ordered temperature capture — confirmed

The exact d1598944...ef095e ABI10 image negotiated Gen2 x1 and its 16-KiB
BAR0 was assigned. Temperature read successfully at enumeration while DDR
startup was still running: raw159 = 31 C, seq2, valid/clock-live, no timeout.
After DDR qualification it read raw162 = 34 C, seq59. After receive-only
observation, STOP and 1.3 s wait, it read 34 C, seq60. All captured words had
no conversion/capture timeout or recovery flag. This establishes the actual
sensor/divider/publication/Qsys/PCIe/ordered-host path and continued refresh
with native PHY stopped. Accuracy remains +/-8 C in the characterized range;
no external calibration, thermal policy or power sensing is established.

The board monitor frequency estimate was 124,999,419.99 Hz relative to host
read windows, not an external calibrated reference. The exact ABI07 baseline
was restored: Gen1 x1, READY, three bad pages, fresh allocation ID zero,
command zero, root policy auto, Adaptec/RAID preserved. Saved kernel delta has
expected enumeration messages and no new AER/RAID fault. See
checkpoint (internal record, not published) and
`<archive>`.
