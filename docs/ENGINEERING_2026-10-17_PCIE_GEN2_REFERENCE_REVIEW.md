# PCIe Gen2 reference review — 2026-10-17

## Result

**Interpretation corrected by the [configuration audit](ENGINEERING_2026-10-17_PCIE_CONFIGURATION_AUDIT.md):**
matching `ep_g2x1.qsys` did not configure a Gen2 endpoint. Its DUT is Gen1,
and the Gen2 helper performs no speed-up transaction. The source comparison
below is historical evidence, not validation of those settings.

**CONFIRMED from the Quartus 25.1 installed vendor files:** the failed Gen2 x1
candidate used the same Stratix V PCIe mode and Gen2 reconfiguration-driver
settings as the installed `altera_pcie_sv_hip_avmm/example_designs/ep_g2x1.qsys`.
The candidate's Qsys has 21 of the reference's 22 connections unchanged; the
remaining reference connection is its BAR0 scratch RAM, replaced by our control
register. Additional BAR2 diagnostics and platform control are our own logic.
For the common IP modules, the only changed HIP parameters are endpoint IDs,
class code and BAR type. The PCIe lane mode stays x1, Avalon width 64, HIP
maximum rate Gen1, and reconfiguration-driver rate Gen2. The Stratix V
transceiver-reconfiguration component settings also match.

Matching the installed example proves only source-level equality. It
does **not** prove the installed example works on this board or host: the
candidate was loaded once and remained at x0, while the known Gen1 image
returned at x1.

The vendor reconfiguration-driver RTL narrows what to investigate. For its
Gen1/Gen2 branch, the driver holds the reconfiguration management write low and
data/address at zero; its Gen3-only branch contains the ADCE programming state
machine. Thus a Gen2 driver transaction sequence is not expected from this IP.
The candidate still has the reference's controller and wiring. The next trace
should verify reset release and clock readiness, then show LTSSM, current speed,
active lanes and any actual reconfiguration-management writes together. Do not
invent a software or RTL Gen2 programming sequence based on the parameter name.

## Reset boundary still differs

The failed candidate's generated Qsys preserves the vendor internal clock/reset
wiring, but our board wrapper drives `reconfig_xcvr_reset_reset_n` high and
generates HIP `npor` from `PERST#` plus a 100-ms counter clocked by the PCIe
reference clock. The recovered Storey Peak community design instead combines
`PERST#` with a reset-value-high Nios PIO for HIP `npor`; its Qsys management
reset is tied inactive. This is a real source-level difference, but its effect
on this card remains **UNKNOWN**. Do not change either reset path without
capturing their timing and the HIP/clock state.

## Build-only SignalTap trace

**CONFIRMED in Quartus 25.1:** splitting the LTSSM, current-speed, and
lane-active buses into individual bit taps allows SignalTap to map all 47 PCIe
analyzer inputs and all 35 management analyzer inputs. The maintained session
is pcie_gen2_startup.stp (not published).
The PCIe analyzer samples on HIP `coreclkout`; the calibration analyzer samples
on `board_clk125`. These domains are asynchronous; their samples must not be
interpreted as cycle-aligned. The trace triggers on HIP-synchronized reset
release and samples synchronized PERST in the same domain.

The first fully mapped compile had negative setup slack at every corner. Its
worst paths ran from the 100-MHz PCIe reference-clock reset counter into the
SignalTap trigger sampled on HIP `coreclkout`: an asynchronous debug-trigger
crossing, not a PCIe datapath failure. The maintained session was corrected to
trigger from the HIP's `npor_sync_pld_clk` and sample `perst_sync[1]`. No timing
exception was added.

The corrected Gen2 x1 project completed synthesis, fit, assembly, and timing
analysis with 0 errors and 216 warnings. SignalTap connected all required
inputs. Multicorner worst-case slack is +2.398 ns setup, +0.056 ns hold,
+4.293 ns recovery, +0.080 ns removal, and +0.400 ns minimum pulse width.
The slow 900 mV/85 C model's worst setup/hold slack is +2.489/+0.127 ns. The
worst setup path is `mgmt_meta[1]` to `mgmt_sync[1]`, the synchronizer path in
HIP `coreclkout`. Quartus still reports incomplete timing coverage: two
unconstrained input ports (103 input paths) and eight unconstrained output
ports (35 output paths). This is positive-timing evidence, **not timing
signoff** and not evidence of Gen2 training. Its SOF is build-only and was not
programmed.

The unconstrained ports are `altera_reserved_tdi`, `altera_reserved_tms`,
`altera_reserved_tdo`, and user LED outputs `led0`–`led4`, `led6`, and `led7`.
They are JTAG/programming and human-indicator signals, not the PCIe, DDR, or
QSFP data interfaces. Their external synchronous timing requirements have not
been specified, so no delays or false paths were fabricated to silence the
coverage report. The PCIe and generated transceiver clocks are constrained.
SignalTap's two acquisition clocks are asynchronous and should be reviewed
separately when interpreting the trace.

Build command:
`PLATFORM_PCIE_LINK_PROBE=1 PLATFORM_PCIE_GEN2=1 PLATFORM_LANE_MASK=x1 bash scripts/build-platform.sh`.
SOF SHA256: `23929d0352988a401d82b348451acdc20a8ae4ac14c7926c3bdd9e0e140ff778`.
Generated Qsys SHA256:
`02f7560ded31e36e17ad29084497841f00ac90528555b8c664bcc71b9d8b918c`.
Maintained SignalTap session SHA256:
`ca7973b3f77a1557888d30c22416dd669444ea23c03afbd9b44f99febae7d4bb`.
Wrapper SHA256:
`1aabbf9581ec761769c6b1134b8f1f86efb3444a251832b210e76e7f36d6317a`.
Build script SHA256:
`938d864f2c0819544bae0779f829c13267af214e6656a6885d299d19380bb5e6`.
Full logs, reports and SOF are in ignored `build/platform.nczWqi/` and
`build/pcie-x1.GUAoDY/`. The tree is dirty; these hashes identify this build
without associating the SOF with a repository revision.

## Current power-up capture candidate and load boundary

The maintained PCIe SignalTap session now has power-up capture enabled for
both analyzers. The PCIe analyzer captures around HIP-synchronized `npor`
release; the separate management-clock analyzer captures transceiver
`reconfig_busy` rising. This is intended to retain the startup interval that
ordinary post-configuration CLI attachment misses. Quartus 25.1 `quartus_stp`
accepted the settings in an isolated round-trip session, and the current
full-fit build maps all 47 PCIe and 35 management inputs.

The latest candidate completed synthesis, fit, assembly and multicorner timing
with 0 errors and 216 warnings. Worst setup/hold slack is +2.324/+0.045 ns;
recovery/removal/pulse minima are +4.036/+0.101/+0.400 ns. The slow 900 mV/85 C
setup/hold values are +2.324/+0.113 ns. The worst setup path is internal PCIe
RX control (`rx_state[7]` to RX FIFO MLAB), not the prior asynchronous debug
trigger. Timing coverage remains incomplete: reserved JTAG TDI/TMS inputs and
reserved TDO plus LED outputs have no external delays. This is positive
reported slack, **not timing signoff** and not evidence of Gen2 training.

Build command:
`PLATFORM_PCIE_LINK_PROBE=1 PLATFORM_PCIE_GEN2=1 PLATFORM_LANE_MASK=x1 bash scripts/build-platform.sh`.
SOF SHA256: `8496f2749e40eb0f19c6f51bcca54c236527a1f4697ef8bf4f6652e21e4cdb7`.
Generated Qsys SHA256:
`02f7560ded31e36e17ad29084497841f00ac90528555b8c664bcc71b9d8b918c`.
Maintained SignalTap session SHA256:
`9cd8e79fd459eddfd62c910a57d23efe41197d0c1b7f75cfabaa8a9691a3ca99`.
Wrapper and build script hashes remain those listed above. The complete
build is in ignored `build/platform.2zFgqi/` and `build/pcie-x1.aujenJ/`.
The source tree is dirty; these hashes identify the candidate without claiming
that it was built from a repository revision.

The pre-load read-only snapshot shows the current ABI 0.7 endpoint at
`0000:02:00.0`, sole child of root port `0000:00:03.0`; its link is Gen1 x1,
with memory and bus mastering disabled and no driver bound. The Adaptec card
is on separate root port `0000:00:02.0`. Root-port runtime power policy is
`auto`; the JTAG chain sees the expected Stratix V device. The exact known
rollback image is ABI 0.7 SOF SHA256
`8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477`, which
previously passed physical DDR transfer and Gen1 x1 enumeration.

## Bounded volatile trial

**CONFIRMED on the card, 2026-10-17:** the exact candidate above was loaded
twice by JTAG SRAM configuration and the known ABI 0.7 image was restored
after each load. On the second candidate load, live config-space readback
reported upstream root port `0000:00:03.0` at 2.5 GT/s, **Width x0**. The
retained endpoint identity listing did not establish responsive endpoint
configuration space. This confirms the candidate failed to establish a link;
no driver,
memory decode, bus mastering or DMA was enabled. After rollback the endpoint
returned to 2.5 GT/s x1, the root port showed x1 with Data Link Layer Active,
bus mastering remained off, and the Adaptec `9005:0285` remained present on
its separate root port. The original root-port power policy `auto` was
restored.

**CONFIRMED in the first candidate's SignalTap acquisition:** Quartus reported
`Power-Up Trigger DONE`, and a 1024-sample power-up buffer was recovered. The
recovered reset and `dlup` columns show synchronized PERST deasserted and
`dlup` low throughout that short window. The raw capture contains the mapped
startup probes, but the maintained session's presentation metadata is stale:
the first exported view exposed only reset and `dlup`; an offline copy exposed
all 13 PCIe data taps, but their original bus grouping/index mapping has not
been validated. The LTSSM, rate and active-lane values therefore remain
**UNVERIFIED** and must not be interpreted from that decoded CSV. The separate
transceiver-calibration analyzer was not successfully exported. The
power-up-trigger mechanism itself worked; the capture is not yet a useful
training trace.

No configuration flash, EEPROM, PCIe bus mastering or DMA was used. The root
port was held at runtime power `on` during the candidate/rollback loads and
returned to its original `auto` value. Both exact images, build inputs,
reports, raw session, CSV exports, host snapshots and command logs are
preserved under
`<archive>`.
The concise [checkpoint record](checkpoints/2026-10-17-pcie-gen2-link-probe.json)
records the image identities and measured host state.
This bounded lab trial does not qualify link recovery, production-driver
behavior or whole-card timing signoff.

The [configuration audit](ENGINEERING_2026-10-17_PCIE_CONFIGURATION_AUDIT.md)
supersedes the next experiment: correct the actual HIP maximum rate and
retain the proven x8-capable width while negotiating x1. A longer SignalTap
capture remains available if the corrected configuration still needs debug.

## Evidence and provenance

- Installed vendor reference Qsys:
  `<quartus-install>/ip/altera/altera_pcie/altera_pcie_sv_hip_avmm/example_designs/ep_g2x1.qsys`,
  SHA256 `d8dadbc341510d6faff60644912d7c213e872e427eff2221cb148f984783a6ca`.
- Previously loaded vendor-pattern candidate Qsys:
  `build/pcie-x1.8DBXGe/pcie_x1.qsys`, SHA256
  `aa44afa2d7afba40ae603c0609df3bba39bfa5a99db3b812cb1209c71efba5a1`.
- Candidate SOF SHA256:
  `752f95f0e76b6e228a3e87be05130aa0b38c3a5a9041d88dfca5ee4616004a55`.
- Installed driver RTL:
  `<quartus-install>/ip/altera/altera_pcie/altera_pcie_hip_ast_ed/altpcie_reconfig_driver.sv`,
  SHA256 `6dcdf8474171d4e91c55726e28836b054380cbbb3edce9c73a44e9f711e448c9`.
- The build script's mapping and earlier live outcome are recorded in
  [PLATFORM_INTEGRATION](PLATFORM_INTEGRATION.md); the current live link is
  documented in [PCIE_LINK_READBACK](ENGINEERING_2026-10-17_PCIE_LINK_READBACK.md).
- Pre-synthesis signal query: `build/pcie-gen2-node-query.txt`, produced from
  the candidate project database with `quartus_cdb`; 0 errors and 0 warnings.

## Earlier incomplete SignalTap iterations

**CONFIRMED in Quartus 25.1 Analysis & Synthesis:** the full two-clock
SignalTap session accepted the PERST/reset, core-status, and calibration
probes, but the completed full compile mapped 37/43 core inputs and 33/38
management inputs. The fitted image is not a usable candidate: it has
unconnected debug inputs and worst-case setup slack of -1.972, -1.420, -0.630,
and -0.310 ns across the four reported corners. This image was not loaded.

The narrower follow-up kept the PCIe-clock analyzer on reset release, `dlup`,
and the synchronized HIP reset, and kept the management analyzer on
transceiver-calibration `reconfig_busy`. Its Analysis & Synthesis report
connected 37/40 PCIe analyzer inputs; the three missing sources are the deep
HIP `ltssmstate_int`, `currentspeed`, and `lane_act` nets. The management
analyzer connected all 35 inputs. Setting the temporary QSF partition netlist
type to `SOURCE` did not retain those three nets. Thus the current trace cannot
answer the key LTSSM/speed/lane question. The narrower iteration was stopped
before fitting or assembly.

The full compile also exposed a source guard collision: platform control and
the no-DDR tie-off both declared the DDR-DMA error wires. The wrapper now
drives the existing platform-control declarations to zero in that no-target
configuration instead of redeclaring them. `SIM_JOBS=8 make check` passed
after this fix. This is a compile/verification fix, not a hardware result.

These iterations led to the per-bit trace above. The full compile also exposed
a source guard collision: platform control and the no-DDR tie-off both declared
the DDR-DMA error wires. The wrapper now drives the existing platform-control
declarations to zero in that no-target configuration instead of redeclaring
them. `SIM_JOBS=8 make check` passed after this fix. The earlier full-compile
log and reports remain under ignored `build/platform.eKKuM1/` and the
disposable project under `build/pcie-x1.8KIDps/`.

This remains a source/build investigation only. No hardware was accessed or
changed and no image was loaded.
