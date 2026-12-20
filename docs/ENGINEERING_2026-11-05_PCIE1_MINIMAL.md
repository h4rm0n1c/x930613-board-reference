# Minimal PCIe1 endpoint (2026-11-05)

## Result

**Build confirmed; not yet run on the card.** `make pcie-minimal-build` builds
the smallest PCIe image: Intel's Stratix V `ep_g1x1` Avalon-MM example on
the PCIe1 Hard IP, x8 lanes, Gen2 maximum, with one BAR0 register driving
LED0. There is no DDR, QSFP, DMA or management logic.

| Item | Value |
| --- | --- |
| SOF SHA256 | `ecd6401d9614f8719f49485a8cc69884aa7f222760fb4633edc77734be97cdd7` |
| Quartus | 25.1std.0, 0 errors, all four timing corners met |
| Worst slack | setup +0.608 ns, hold +0.033 ns, recovery +1.123 ns, removal +0.088 ns |
| Fit | 5,608 ALMs (3%), 37 pins, 8 RX / 9 TX transceiver channels |
| Pins | all 37 QSF location assignments match the fitted `.pin` file |
| Preserved | `<archive>` (SOF, reports, Qsys, build log, source manifest, `SHA256SUMS`) |

## How it differs from earlier PCIe1 x8 images

Source: `hardware/pcie_x1_bringup/rtl/pcie1_minimal_top.sv`, derived from
`pcie_x8_pcie1_top.sv`.

1. **`test_in` = `0xA8` instead of `0x88`.** Every earlier image of ours
   used `0x88`. Intel's documented value is `0xA8`:
   - Intel's Stratix V hardware dev-kit top installed with Quartus
     (`ip/altera/altera_pcie/altera_pcie_sriov/hw_devkit/top_hw.v`) sets
     bits [4:0] = `01000`, bit 5 = 1, bits [31:6] = 2.
   - Intel's V-series PCIe guide "Test Signals" table: bit 5 = 1 prevents
     the LTSSM from entering compliance mode; bits [4:3] must be `01`; bit 7
     disables low-power negotiation (recommended).
   - Macnica FAQ 128221 recommends `32'hA8` for Stratix V/Arria V/Cyclone V.
   - Intel's compliance helper (`altpcierd_compliance_test.v`) holds bit 5 high
     in normal operation; its comment says that with it low "LTSSM returns to
     COMPLIANCE state".
   The community Catapult designs (`pp-sp-reference-design`, `pcieledblink`)
   use `0x90`, which sets bits [4:3] to `10` against the documented `01`.
   Evidence level: vendor docs and vendor source. The Stratix V guide PDF
   (`ug-01097-1_5.pdf`) is no longer downloadable from the earlier Intel URL.
2. **Registered HIP reset release.** The 100-ms boot counter now sets a
   registered `boot_reset_done` flag (as in `pcie1_inventory_top.sv`) instead
   of feeding a 24-bit compare straight into the HIP's asynchronous `npor`.
   The delay is unchanged.
3. **Constraints** match `hardware/platform/constraints/platform.sdc`: Intel's
   `alt_xcvr_reconfig.sdc`, plus a false path from `boot_reset_done` to the
   HIP's own reset synchronizers only.

The first build without changes 2 and 3 failed timing: `board_clk125` setup
−1.700 ns inside the vendor transceiver AVMM logic, and recovery −3.090 ns
from the boot counter into HIP `SYNC_DATA_REG13`. Most earlier standalone
PCIe test images also show negative slack in their saved reports. The
platform images that met timing were x1-lane builds (1 RX deserializer).

## What this can and cannot explain (INFERRED)

`test_in` bit 5 clear allows the LTSSM to enter Polling.Compliance. That fits
the observed x2 and Gen2/Gen1 x8 flapping. It does **not** explain the
attempt 08–10 captures in which the LTSSM stayed in Detect with no active lane
after a live JTAG reload. Treat this image as one controlled variable, not a
complete fix.

## Remaining warnings

- Two "illegal" generated clocks on transceiver channel 4's RX PCS. In the x8
  bonded configuration channel 4 provides the TX clock and has no RX
  deserializer in use (8 RX of 9 channels). The Nov 4 timing-clean PCIe-only
  image showed the same warnings. Harmless: INFERRED, not proven.
- Unconstrained ports: PERST#, JTAG and LED0 (asynchronous or static).
- Several vendor SDC filters match nothing (unused options in this config).

## Next gate (hardware, separately reviewed)

Needs explicit approval. Card must first be power-cycled at the wall back to
the factory image.

1. Volatile JTAG load, then the existing link-only runner: does it reach and
   hold Gen2 x8? Compare with `pcie1_inventory` (same HIP, `0x88`).
2. The decisive test is startup-equivalent: image present before BIOS scans,
   then a warm reboot. That needs a flash write and explicit user approval.

## Volatile link trial, 2026-11-10 — failed (CONFIRMED)

Evidence: `<archive>`
(runner `run-link-trial.py`, adapted from Nov 4 attempt 04; samples, logs,
`trial-result.json`). No BAR access, bus mastering, DMA or persistent writes.

- Baseline after a fresh boot: factory `1414:b100`, root `00:03.0` Gen3 x8
  (`LnkSta 0x7083`). The user reports the BIOS now sets this slot to x8x8
  bifurcation at Gen3. Root `00:03.0` reports LnkCap x8; no `00:03.2` appears.
- Root link disabled, minimal SOF loaded over JTAG ("Configuration
  succeeded"), link re-enabled: all 240 samples over 60 s read `0x5001` (width
  0, DLL inactive, Training clear). Root Slot Status shows `PresDet-`.
- ABI 0.7 rollback, same procedure: identical, 240/240 samples `0x5001`.
- Follow-up: root Target Link Speed lowered from 8 GT/s to 2.5 GT/s with ABI 0.7
  loaded: 60/60 samples over 30 s still `0x5001`. Restored to 8 GT/s.
- Kernel logged nothing during the trial. Final state: root link disabled
  (`LnkCtl 0x0050`), power policy `on`, endpoint removed, RAID intact. A full
  power-off is needed to return to the factory image.

Interpretation (INFERRED): after any live JTAG load, the root port never sees
the card's receivers, so training never starts. That is independent of the
image (`test_in`, reset release) and of the host's target speed. It matches
attempt 04 and attempts 08–10 (LTSSM held in Detect, no active lane). Hot JTAG
loads worked in this slot on 2026-10-22..25 (ABI 0.7 at Gen1 x8), when the
factory image enumerated at Gen2 x8. Something changed by 2026-11-04: the slot
BIOS setting (now Gen3, x8x8) is the candidate change, not yet tested.
Untested lead: board parts between connector and FPGA (U9 is recorded as
PI6CEQ20200) could need the factory image's configuration to pass receiver
detection.

This test path cannot judge an image. The next meaningful test has the image
present before BIOS link training (flash boot, or JTAG load and then a host
reset that asserts PERST#).

## JTAG probe diagnosis, 2026-11-10 (CONFIRMED on our card)

`make pcie-probe-build` builds `pcie1_probe_top.sv`: the minimal endpoint plus an
In-System Sources & Probes block (`scripts/read-pcie1-probe.py`) showing refclk
frequency, PERST#, LTSSM (current and every state seen), lane_act, dlup and
per-lane RX signal-detect / CDR lock. SOF
`226c3990b102777c958ebe00a6a6d805b34274b78599fba1d3ec845edd4d6493`. Its only
negative-slack paths (−0.813 ns) are the probe's own first-stage synchronizers
from HIP `coreclkout` into `board_clk125`; endpoint paths meet timing.

Probe readings (`probe-disabled.json`, `probe-enabled.json`):

- refclk 100.001 MHz; PERST# high; boot reset done. Clock and reset are fine.
- The FPGA cycles Detect.Quiet → Detect.Active → Polling.Active (briefly
  Polling.Compliance even with `test_in` 0xA8) → Detect, every few seconds.
  Reaching Polling means the FPGA's TX detected the host's receivers.
- RX signal-detect and CDR lock stayed 0 on all eight lanes, before and after
  the root link was re-enabled. The host never transmits.
- Root `00:03.0`: 50/50 samples `0x5001`, `PresDet-`. The host never detects
  the FPGA's receivers.

The failure is one-directional: FPGA TX → host RX detection works; host TX →
FPGA RX detection fails, so the host stays in Detect.

Control: attempt 03's composite SOF (`90a1e06c…`), which trained to x8 on
2026-11-03 from the same factory-Gen3 starting point, now gives 150/150 root
samples `0x5001`. **The cause is not in our newer images.** Something on the
host or board side changed after attempt 03. The user reports the slot is now
set to x8x8 bifurcation at Gen3; when that was set is the open question.

Final state: probe SOF loaded, root link disabled (`LnkCtl 0x0050`), power
policy `on`, RAID intact, no kernel PCIe errors.

## Retest after BIOS change to x16 / Gen2, 2026-11-10 (CONFIRMED)

After a reboot with the slot set back to x16 (no bifurcation) and Gen2, the
factory image linked at Gen2 x8 (root LnkCap x16, 5 GT/s). The same runner
(`run2-x16gen2/`) failed identically: minimal candidate and ABI 0.7 rollback
both 240/240 samples `0x5001`. With ABI 0.7 loaded, Retrain Link (40/40) and
a Secondary Bus Reset pulse (60/60) also left the root at `0x5001`.

**Bifurcation and Gen3 are ruled out.** Host kernel (6.12.90, installed June),
command line and port driver are unchanged since before Nov 3. Every failing
attempt since attempt 04 disabled the root link around the JTAG load; the
October loads that worked did not (`scripts/load-pcie-idt-trace.sh`), though
attempt 03 did and still trained. Next discriminating test, needs the factory
image (fresh power cycle): toggle root Link Disable with the factory image and
no JTAG load. If the factory link does not return, the host port's behavior
after Link Disable is the fault; if it does, test an October-style load
(no Link Disable, endpoint remove, load, rescan).

Follow-up, same boot (`run3-no-link-disable/`): root link left enabled, probe
SOF loaded over JTAG with no Link Disable: 200/200 root samples `0x5001`; FPGA
cycles Detect/Polling with no RX signal on any lane. Not conclusive, because
the root had already been through Link Disable earlier in this boot. The clean
test is an October-style load as the *first* action after a power cycle.

## Warm reboot with the probe image loaded, 2026-11-10 (CONFIRMED)

Evidence: `run4-first-action/` (`probe-pre-reboot.json`, `probe-post-warm-reboot.json`).
Probe sticky fields were cleared, then the host was warm-rebooted (SysV
`shutdown -r`). The FPGA kept the probe image (JTAG ID present, heartbeat
running), so a warm reboot does **not** restore the factory image.

- PERST# was asserted during the reboot (`perst_low_seen=1`), and the BIOS
  trained a freshly reset root port that had never been link-disabled.
- Result unchanged: no endpoint enumerated; root `00:03.0` LnkSta `0x1001`
  (x0). FPGA: refclk 100.001 MHz, LTSSM cycling Detect → Polling (briefly
  Compliance), RX signal detect and CDR lock never set on any lane.
- Host SMBus reads (read-only): TMP411 local 31 °C / remote 32 °C; INA219
  bus 12.256 V, shunt 0.46 mV (≈0.46 A at 1 mΩ). Not thermal or supply.

**Root-port Link Disable is ruled out.** With one of our images loaded, the
host cannot detect the FPGA's receivers even after a full PCIe reset sequence.
History (root samples per attempt): attempt 03 trained x8 (unstable), attempt
04 rollback reached only x2, and from attempt 05 (2026-11-04) onward no image
of ours has trained at all, while the factory image keeps linking at x8 after
each power-off. INFERRED lead: our image's RX side is held powered down or in
reset (for example, transceiver calibration not completing). That would let
the FPGA's TX detect the host while the host never sees FPGA receivers. Next:
probe v2 adds `reconfig_busy`, per-lane cal-busy, analog reset, powerdown and
lock-to-ref (`scripts/patch-pcie-diag.py`).

## Probe v2: transceiver state, 2026-11-10 (CONFIRMED)

SOF `2955b32057e621d0392403adb05cb3d05abd99ccb01d6efe4a12162b72555688`
(`make pcie-probe-build`; all corners meet timing, worst hold +0.055 ns).
Evidence: `run5-probe-v2/`. PIPE powerdown/txdetectrx/phystatus/rxstatus are
dedicated HIP-to-PCS routes and cannot be tapped (Quartus 11193/11216); they
are tied to zero in the diag vector.

Loaded over JTAG with the root port enabled (fresh since the warm reboot):

- Startup sequence ran: every cal-busy, analog-reset and powerdown bit was
  seen high, and `reconfig_busy` was seen both high and low.
- Steady state: `rx_cal_busy`, `tx_cal_busy`, `rx_analogreset`,
  `xcvr_powerdown` all 0 on 8 lanes; `reconfig_busy` 0; TX PLL locked; HIP
  `reset_status` 0; all 8 RX CDRs locked to reference.
- Unchanged: LTSSM Detect ↔ Polling, RX signal detect 0 on all lanes; root
  `00:03.0` LnkSta `0x1001`.

**The "RX held in calibration/reset/powerdown" hypothesis is ruled out.** The
FPGA's receivers are powered, calibrated and out of reset as far as the
fabric can see, yet the host still detects no receivers and sends nothing.
INFERRED: the fault sits between the host transmitters and the FPGA RX pins
(board path, connector, or a board part whose state depends on the running
image), not in the HIP's startup sequencing.

## Clean first-action test after reseat, 2026-11-10 (CONFIRMED)

User reseated the card with the host powered off; BIOS slot at Gen2 (root
LnkCap now x8, so bifurcation is still on). Factory `1414:b100` came up at
Gen2 x8 (`0x7082`). First action (`run4-first-action/run-october-style.py`,
probe v2 SOF `2955b320…`): endpoint removed, JTAG load with the root link left
enabled (never link-disabled this boot). Result: 240/240 root samples
`0x5001`; probe v2 identical to the earlier read (transceivers calibrated, out
of reset, powered, locked to reference; no RX signal; LTSSM Detect ↔ Polling).
Root isolated afterwards (`LnkCtl 0x0050`); RAID intact.

**Link Disable, host-port state and card seating are ruled out.** The factory
image links; every image of ours, loaded either way, is not detected by the host,
although our transceivers report a normal startup. Open: what the factory
image does on the board-facing side (RX analog settings or other pins) that
ours does not, and why the Nov 3 composite SOF trained then but not now.

## Nov 3–4 command-log audit, 2026-11-10

All 2,006 commands in the session log between 2026-11-03 and
2026-11-04 (UTC) were reviewed. Hardware-touching actions: volatile JTAG
loads, root-port Link Control writes (disable, retrain, target speed),
endpoint remove/rescan, root power policy, Signal Tap captures, reboots and
power-offs. **No flash, EEPROM or I2C write occurred;** the "flash" commands
were offline `quartus_cpf` conversions. Nothing persistent on the card was
changed.

Link history of our images (root samples per checkpoint): October ABI 0.7
Gen1 only (x8, also x4/x2/x1 and idle narrowing); 11-03 attempt 02 rollback
Gen1 x2; attempt 03 x8 flapping; 11-04 attempt 04 rollback x2; from attempt 05
onward never detected. Factory image: Gen2/Gen3 x8 throughout.

INFERRED: our images have always had marginal PCIe electrical behavior on
this board; the margin has narrowed until receiver detection fails. Lead:
board-specific transceiver analog settings (RX termination/VCM, equalization,
TX VOD/pre-emphasis) in the factory image that our Intel-default builds lack.

## Factory HIP vs ours, 2026-11-10 (CONFIRMED offline; decode in progress)

Preliminary offline bitstream decode (controlled fixtures vs both factory
bodies; the released settings and method are in [manual chapter 05](../manual/05-pcie.md)): the factory's enumerating identity
`1414:b100` is configured in the Hard IP at site **X0**. Factory image 1
leaves X202 unconfigured; image 0 has `b100` at X0 and `b101` at X202. Only
`b100` has ever enumerated on our host.

Our images, including the ABI 0.7 image that worked in October (fit report in
`20261015T153653Z-abi07/build-artifacts.tar.gz`), use **PCIEHIP_X202_Y12_N79**
on transceiver bank B0R (RX0 AV2, refclk AF6/AF5, PERST AB28). The X0 HIP is on
bank B0L (refclk AF34/AF35, PERST AC28; the old `pcie_x1.qsf` group). In the
transceiver fields decoded so far, the factory X0 channels and our X202
channels differ little apart from which bank is used.

INFERRED: we have always used the opposite bank and HIP from the factory link.
That matches our Gen1-only, variable-width history. Next: confirm which slot
lanes each bank reaches, then build the minimal endpoint on X0/B0L.

## Factory-HIP probe build, 2026-11-10 (built, not yet run)

Decode result ([manual chapter 05](../manual/05-pcie.md)): the boot image enables both HIPs;
the full-slot identity `b100` is on X0/AV38, our images always used X202/AV2.
Six static transceiver fields differ (VCCR/VCCT mode 1.0 V vs 0.85 V, RX VCM
0.70 vs 0.55 V, CTLE 7 vs 1, EQ bandwidth full vs half, TX pre-tap inversion,
refclk DC-coupled external termination vs 100 Ω OCT).

`make pcie2-probe-build` (`project/pcie2_probe.qsf`, `PCIE_LANE_GROUP=2`, no
second-HIP shim): the probe v2 endpoint on `HSSIGEN3PCIEHIP_X0_Y12`, RX0 AV38,
refclk AF34/AF35, PERST AC28, with all six factory settings. SOF
`b273b18423b73a5fd01f487d935ba79cc7a8f85a50e43d4ae7a59928397fd1b4`; 0 errors,
all corners met (worst hold +0.056 ns); no XCVR assignment ignored. Saved
with runner `run-factory-hip.py` in `run6-factory-hip/`. Next: power cycle to
the factory image, then load as the first action (no Link Disable).

## Factory HIP + factory transceiver settings: Gen2 x8 link, 2026-11-10 (CONFIRMED)

`make pcie2-probe-build` (`hardware/pcie_x1_bringup/project/pcie2_probe.qsf`):
same probe top, moved to the factory's Hard IP `PCIEHIP_X0_Y12_N79` (bank B0L,
RX0 AV38, refclk AF34/AF35, PERST AC28, no second-HIP shim), plus the decoded
factory transceiver settings (`XCVR_VCCR_VCCT_VOLTAGE 1_0V`, refclk
`DC_COUPLING_EXTERNAL_RESISTOR`, RX linear equalizer 7, RX EQ bandwidth full,
TX pre-tap inversion; see [manual chapter 05](../manual/05-pcie.md)). SOF
`b617b4785ddfc77e6d59a4f18333f610d96623363e6a41c6b200419fc42beaac`; all corners
meet timing (worst hold +0.033 ns). Evidence: `run6-av38-factory-settings/`.

Volatile JTAG load from the isolated state (probe v2 loaded, root link
disabled), then root Link Disable cleared:

- Root `00:03.0`: 120/120 samples `0xf082` (Gen2 x8, DLL active) in 60 s; after
  rescan, a further 240/240 `0xf082` over 60 s.
- Endpoint `1172:0001` enumerated at 5 GT/s x8; no driver bound, command
  register zero (Mem/BusMaster off). BARs assigned by the kernel only.
- FPGA probe: LTSSM L0, lane_act 8, dlup 1, RX signal detect and CDR lock on all
  8 lanes.
- RAID `01:00.0` and the host's RAID volume intact; no AER messages.

**This is the first full-width Gen2 link from any of our images, and it came from
a hot JTAG load.** Cause, INFERRED: our images used the other HIP/bank (X202,
AV2 group), which is not the factory's full-slot link path. The transceiver
settings were changed at the same time, so their separate contribution is
UNKNOWN (an X0 build without them would separate the two). Still to
do: warm-reboot (PERST#) survival, Gen3/native IP, and moving the platform
(DDR/DMA/QSFP) onto X0/AV38.

## Factory-HIP probe: Gen2 x8 link, 2026-11-10 (CONFIRMED)

Evidence: `run6-factory-hip/`. Power cycle to factory `1414:b100` (root
`0x7082`, Gen2 x8; BIOS slot Gen2, x8x8 bifurcation on). First action: endpoint
removed, `pcie2_probe.sof` (`b273b184…`) loaded over JTAG, root link left
enabled.

- Root reached a stable link immediately: 12/12 training samples, then 240/240
  hold samples over 60 s at `0xf082` (5 GT/s, x8, DLL active).
- Endpoint `1172:0001` enumerated; LnkSta Gen2 x8; BAR0/BAR2 assigned; command
  register 0 (no memory decode, no bus master). No AER or kernel errors.
- Probe: LTSSM L0, `lane_act` 8, `dlup` 1, RX signal detect and CDR lock on all
  eight lanes; LTSSM history includes Recovery.Speed (Gen1→Gen2 change).
- The runner reported `link_held: false` because its hold check required the
  endpoint's own DLL Link Active bit, which this HIP leaves 0 (optional
  capability). Re-scored with endpoint presence plus matching speed/width:
  0/240 bad. Fixed in `run-link-trial.py` (original kept as
  `.pre-20261110-dllfix`).
- The runner then isolated the root. Clearing Link Disable retrained to Gen2 x8
  within 0.25 s and the endpoint re-enumerated: live re-enable now works too.

**Result: our image links at Gen2 x8 on HIP X0 / AV38 with factory transceiver
settings.** Both the HIP move and the six settings changed together; which is
necessary is not yet isolated. Card left with the probe image linked at Gen2
x8, root enabled, endpoint present without a driver; RAID intact.

## 2026-11-10 evening: DDR/DMA platform on HIP X0

Build: `CATAPULT_QUARTUS_SEED=3 PCIE_GEN2=1 PCIE_LANE_MASK=x8 make
catapult-diag-ddr-dma-build` (`build/catapult-diag.wZkALp`, SOF `8e88f0ad…`).
HIP X0 is now the default in `build-catapult-diag.sh` and `build-platform.sh`
(`CATAPULT_PCIE_HIP=x202` keeps the old path and its LD_PRELOAD shim).

Timing on X0 first failed (seed 2): recovery −3.8 ns from
`app_reset_release` into the CDC reset synchronizers, −2.4 ns from
`hip_reset_release` into the HIP's npor synchronizers, −2.2 ns into
`app_reset_release` stage 1, and a −0.116 ns intra-clock setup miss. The
recovery paths are asynchronous-assert reset synchronizers whose X202
placement happened to pass; false paths were added in
`pcie1_inventory.sdc` and the embedded SDC of `build-catapult-diag.sh`.
Seed 3 meets all four corners (setup +0.102, hold +0.025, recovery +0.713,
removal +0.098 ns); seed 4 fails hold (−0.014 ns) yet its script exited 0,
so the build flow has no timing gate. Unconstrained input paths fell from
117 to 91; no critical warnings. VCCR/VCCT_GXBL1 = 1.0 V (QSFP builds already
used 1.0 V on the right side).

Card (CONFIRMED): hot JTAG reload over the running X0 probe, no reboot or
power cycle — Gen2 x8, 240/240 hold samples, platform `ready`, DDR degraded
with 2 bad / 1,048,574 usable pages (same as October). `run-pcie-ddr-workflow.py`
round trip, 2 pages × 4 KiB xorshift32: PASS, cleanup restored. The first
attempt used the 8-byte helper and was correctly refused before BME (profile
mismatch); the x8 image needs `build/pcie-ddr-roundtrip128`. Evidence:
`<archive>`.
