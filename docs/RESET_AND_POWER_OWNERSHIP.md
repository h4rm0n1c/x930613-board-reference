# Reset, power and supervision ownership

2026-10-27. Microsoft X930613-001 / Catapult v2. Offline evidence audit.
No programming, reset, power cycle, register access or driver change occurred.
This is a functional ownership map, not a reconstructed PCB schematic.
Source evidence describes current files; it does not establish the source of
an older saved SOF or the implementation of Microsoft's factory fabric.

## Ownership map

CONFIRMED is qualified by the evidence context in each row. A vendor pin
capability does not establish that pin's connection on our PCB.

| Mechanism | Source / owner | Affected object | Evidence and boundary | Remaining question |
| --- | --- | --- | --- | --- |
| Slot supply removal | Host/platform power system | Rails supplied by the slot; FPGA POR when monitored supplies fall | Vendor architecture; exact board rail partition is **UNKNOWN**. PCIe link reset and resource rescan are not supply removal. | Which branches are powered from each slot supply, including USB/JTAG? |
| Hot-swap cutoff | PU12 candidate ES1010SI and external pass FET; EN owner unknown | The branch through that pass FET | **COMMUNITY-CONFIRMED** identity in both board BOMs; **CONFIRMED vendor capability**: overcurrent timing/latch-off and EN-controlled recovery. Actual branch and settings **UNKNOWN**. | EN source, switched branch, timing capacitor and gate/FET net? |
| Buck-regulator enable and power-good | User-identified EN2342QI/ER3105DI and related power parts | Their respective output rails | **CONFIRMED reported identities and vendor interfaces**. Rail destinations and enable/POK routing remain **UNKNOWN**. | Hardwired, cascaded, external logic or FPGA-controlled enables? |
| Core-power candidate | PU1 candidate EC7100VQI and external power stage | Converter output selected through hardware controls | **COMMUNITY-CONFIRMED** controller identification; Pikes BOM labels PU1(PU10?) ambiguously. Exact installed reference, output and VS ownership **UNKNOWN**. | Which part drives EN and voltage-select inputs, and which rail is supplied? |
| External reset/watchdog candidate | PU17 has community marking70H; actual identity unknown | None assigned | **UNKNOWN on our card**. Manufacturer tables permit both an LDO and a reset/watchdog family with this marking. | Actual package/full mark and pin function? Do not assume a required heartbeat. |
| Dedicated configuration reset | nCONFIG, FPGA ballAK35 | FPGA configuration state | **CONFIRMED retained factory capture**: input cell18 is high in8/8 samples. Vendor defines its active-low configuration-reset role. External source/pull-up **UNKNOWN**. | What can pull this board net low? |
| Configuration status | nSTATUS atAM5; CONF_DONE atAH6 | Configuration handshake/status | **CONFIRMED package/model evidence**. CONF_DONE input cell1503 is high in8/8 factory samples. No qualified nSTATUS input cell was found in the inspected BSDL. | Other board-level drivers, fan-out and fault connections? |
| PCIe external reset | PERST inputs AB28 and AC28 in reference maps | Corresponding HIP; wider fabric effects depend on the image | **CONFIRMED current source / COMMUNITY-CONFIRMED maps**. Current selected HIP combines PERST with a configuration-time delay. Shared/independent PCB reset routing is not established. | Exact host-to-board reset wiring and per-image reset scope? |
| FPGA remote update | Remote-update hard block plus factory/application fabric | Reloads configuration; enabled application watchdog can return to factory | **CONFIRMED vendor contract and offline field controls**. Actual factory enable/timeout/feed/retry remain **UNKNOWN**. | Which fabric logic drives update and timer service? |
| USB/JTAG operation | FT232H bridge and JTAG command issuer | TAP state, or FPGA configuration when programming instructions are issued | **CONFIRMED card programming records / source inspection**. Inspected bridge initialization leaves auxiliary GPIOs as inputs. No direct FTDI-to-nCONFIG route is established. | Any additional GPIO/EEPROM-configured board control route? |
| DDR device/controller reset | DDR vendor IP, memory_mem_reset_n and afi_reset_n | DDR initialization, device reset and clients using AFI reset | **CONFIRMED current source**: DDR external reset input is tied deasserted; local AFI reset drives memory clients. No direct PERST connection to that external reset input. | Reset-event behavior and ownership across a host reset, for each exact image? |
| Application/thermal inhibit | Current platform_supervisor | Application readiness and memory permission | **CONFIRMED current source**: thermal_inhibit gates permissions while clock-ready control remains available. This module does not drive board power or reconfiguration. | Complete integrated policy and hardware alarm routing? |
| External temperature alarm | TMP411 ALERT/THERM capabilities | Unassigned board destination | Device identity/settings have prior evidence; alarm-to-reset/power routing is **UNKNOWN**. Mt Granite temperature-reset behavior is not Storey Peak wiring evidence. | Does either output reach FPGA, power controls or only indication? |
| Host health polling and fault containment | Current Linux control driver | Event draining, IRQ service, BME and device access | **CONFIRMED current source**: failed MMIO stops access/BME. PCIe error handling requests framework recovery. Its slot_reset callback validates recovery; it does not itself prove PERST assertion or a power cycle. | Which recovery method does each host choose, and what card state survives? |
| Clock loss / clock enable | U9 buffer, U4 oscillator, PLLs and image reset logic | Clocked services and readiness | Existing component/register evidence; enable/output routes remain partly **UNKNOWN**. Loss of a clock is not an identified cause of configuration reload. | Which clocks affect which reset domains? |
| Bus isolation / jumpers | U74 EN and JP1 function unknown | Management bus connectivity, or an unassigned function | U74 is a bus repeater, not an established whole-card reset controller. JP1 function is **UNKNOWN**. | Actual EN/strap connections? |

## What the current source actually connects

The PCIe HIP reset now uses asynchronous assertion and core-clock-synchronized
release:

```verilog
wire hip_npor_async_n = pcie1_perst_n && boot_reset_done;
pcie_reset_release_sync hip_reset_release (
    .clk(idt_ctrl_clk_clk),
    .async_reset_n(hip_npor_async_n),
    .reset_n(hip_npor_n)
);
```

[Inventory top](../hardware/board_inventory/rtl/pcie1_inventory_top.sv) uses a
configuration-time count for `boot_reset_done`. That counter does not restart
merely because PERST changes. The release synchronizer waits two `idt_ctrl_clk`
edges after both PERST and the boot delay are deasserted. The Qsys generator
connects DUT.nreset_status to the control block and host-side pipelines.

**2026-11-04 timing finding:** the preceding PCIe-only x8/Gen2 fit showed
HIP recovery slack of -2.774 to -0.937 ns across four corners. The direct
release crossed from the 100 MHz reference-clock domain into the HIP's 250 MHz
`coreclkout` domain. A two-stage synchronizer now asynchronously asserts and
releases `hip_npor_n` on `idt_ctrl_clk_clk`, which the generated Qsys system
connects to HIP `coreclkout`. The new fit reports positive four-corner
recovery slack of +1.165 to +2.061 ns and positive removal slack of +0.111 to
+0.200 ns. The source and timing model are **CONFIRMED**; hardware behavior is
not qualified by the link trial: the exact image loaded but the root link never
reported DLL-active in 240 samples. ABI0.7 rollback restored enumeration but
only at Gen1 x2. The design also has remaining unconstrained external I/O and
generated-clock warnings, so these results are not full-design timing signoff.

**2026-11-04 HIP reset review:** Quartus 25.1 generates
`enable_power_on_rst_pulse_hwtcl=0` for this HIP. Its installed wrapper combines
`npor` with `pin_perst`, synchronizes the reset inside the HIP on `pld_clk`, and
gates core reset release on `pld_clk_inuse`. Intel's [Stratix V HIP guide,
section 10](https://cdrdv2-public.intel.com/655062/ug-01097-1_5.pdf) describes
the same wait-for-clock sequence and a 32-cycle release. Our fabric release
also waits on HIP `coreclkout`; if that clock is absent while HIP `npor` is
asserted, it cannot release. This is a **plausible risk**, not a confirmed cause
of the failed link. Capture PERST, `boot_reset_done`, fabric `npor`, raw
`coreclkout`, HIP reset status and LTSSM using the independent PCIe reference
clock before changing reset logic.

[DDR top](../hardware/board_inventory/rtl/catapult_diag_top.sv) supplies the
board clock and constant1 to the DDR controller's external reset input.
Memory clients use the controller's afi_reset_n. Native and temperature
acquisition have board-clock release chains, independent of the selected HIP
reset. Their host command/result interfaces have separate reset handling;
this does not make all network operations independent of a host reset.

Consequently a host-interface reset must not be treated as proof that DDR was
cleared, allocation ownership vanished or every background service restarted.
Conversely, these connections do not prove that memory contents survive an
actual reset event. Keep DMA uncertainty, CDC cleanup and session/epoch
ownership explicit. These are source-as-found facts, not new hardware tests.

The supervisor's thermal inhibit changes service permission. The driver's
250-ms poll supplies host event recovery. Neither establishes a board-level
power watchdog. FPGA reconfiguration, role reset, link reset and power removal
need separate names in diagnostics and recovery procedures.

## Power protection is a separate branch

The newly archived [ES1010SI vendor datasheet](https://docs.altera.com/api/khub/documents/tWq_6i7OLONDAgJn~pPxDw/content),
RevA March2014, describes an external-FET hot-swap controller. It can time an
overcurrent condition and latch the FET off. Recovery uses EN low then high.
POK monitors undervoltage at ISEN+; CLTIM supplies the overcurrent-latch
indication. POK is not a statement that every FPGA rail is healthy.

| Vendor pin | Function | Board connection |
| --- | --- | --- |
|3 GATE | External pass-FET drive | **UNKNOWN** |
|6 CLTIM | Current-limit timing / latch indication | **UNKNOWN** |
|7 POK | Undervoltage indication | **UNKNOWN** |
|8 EN | Enable / latch recovery control | **UNKNOWN** |

This is not a proven card fault or an instruction to toggle EN. It identifies
a recovery mechanism that an FPGA reload may not address if its supply branch
has been disconnected. Full branch routing, current thresholds and timing are
not established by the part number or a generic application schematic.

The OCS mezzanine specification separately defines host MEZZ_EN, a3.3-V power
enable input, and12-V supply. This is useful Pikes Peak interface evidence.
It does not connect MEZZ_EN to any Storey Peak PCIe-card net. Treat the designs
as closely related, retaining the connector and revision qualification.

## Unknown components: evidence before function

| Item | Strongest retained evidence | Consequence |
| --- | --- | --- |
| U65 | User reports DG04AP0500. Storey BOM says F DG06A/unknown. Pikes BOM row19 says dual N-channel MOSFET with inconsistent Infineon/AON7812 notes. | A power-stage role is a **COMMUNITY-CONFIRMED related-board claim / INFERRED lead**. Our part and connections remain **UNKNOWN**. It is not an established watchdog. |
| PU17 | Storey BOM lists70H. No additional own-card PU17 transcription was found in reviewed user session records. | Treat the marking as community evidence, not an installed-part identification. |
| U73 / near-flash16-pin part | Community marks MX6 and AUPK U610 remain unresolved. | Do not assign a CPLD, sequencer or reset driver from package position alone. |
| PU12 | Both community BOMs identify ES1010SI; photographs provide location/package context. | Candidate hot-swap branch deserves source reconciliation; fitted identity/routing are not own-card measurements. |

For70H, primary manufacturer tables demonstrate a real marking collision:

| Candidate family | Evidence | Distinguishing pin roles in SOT-23-5 / SOT-25 |
| --- | --- | --- |
| Nisshinbo RP101N251B | Official RP101 datasheet p32 assigns70H to a2.5-V LDO. | Pin1 input,2 ground,3 enable,4 NC,5 regulated output. |
| Torex XC6111 | Official shared-family datasheet p24 permits7 +0 +H: reset/watchdog family, A1 timing code, with H used for two voltage options. | Pin1 reset output,2 ground,3 manual reset,4 watchdog input,5 supply. |

Neither row identifies PU17. The Torex family can leave WD open when unused;
even identifying a watchdog-capable part would not establish an active
heartbeat requirement. Full marking layout, package, other assembly BOMs and
documented pin connections are discriminators. An isolated three-character
mark or flat logic-level capture cannot select one candidate.

The RP101 PDF is archived and its marking table was inspected visually. The
Torex official PDF was readable through web rendering; direct downloads
returned403. Its table evidence is recorded as a transcription with URL/pages,
not a falsely acquired PDF. EC7100 download also failed; its unverified
board assignment remains community evidence.

## Photos and captures: what they can establish

All five user photographs were reviewed and checked against their preserved
hashes. X930613-001 REV B and power-stage regions are visible. The archive
does not establish that the pictured assembly is the currently installed
serial; retain that distinction. Surface placement does not prove buried
traces or a net connection.

The October22 factory SAMPLE log gives nCONFIG high and CONF_DONE high in all
eight captures. This establishes sampled pin levels, not the external driver,
power-enable chain or a reset waveform. The inspected model has no qualified
nSTATUS input cell, so no nSTATUS level is claimed.

The inspected FTDI bridge initialization drives the four JTAG pins and leaves
the remaining low/high GPIOs as inputs. It is not a recovered dedicated
nCONFIG control path. USB-device reset, TAP reset and FPGA programming remain
different operations.

## Next discriminators

1. Resolve PU17's actual identity and pin roles from assembly-specific visual
   records or source. The primary marking collision makes this a useful
   external-supervision question, without requiring a meter or assuming a timer.
2. Seek the owners of nCONFIG, PU12.EN and regulator EN/POK in board-specific
   drawings, BOM revisions and visible route evidence. Preserve unknown edges.
3. Keep factory RSU and host control as parallel branches. A future reviewed
   factory capture should retain image identity, reset cause and RSU state;
   a host recovery record should state the actual reset method and memory epoch.
4. Qualify our reset-domain contract independently of factory reverse engineering.
   Target host reset during owned work, CDC cleanup and retained-memory ownership
   after simulation/recovery review. Do not infer a whole-card reset from link loss.

No new reset or pin-drive experiment follows from this map. Physical continuity
probing is not a dependency. A schematic-quality power/reset net map and an
external watchdog identity remain unresolved outcomes, not completed results.

Evidence: [checkpoint](checkpoints/2026-10-27-reset-power-map.json), local archive
`<corpus>/analysis/reset-power-map-20261027/`.
Related records: boot policy (not published),
[power parts](POWER_COMPONENTS.md), legacy reset (not published),
[physical groups](DUAL_HIP_AND_BIFURCATION_RE.md).
