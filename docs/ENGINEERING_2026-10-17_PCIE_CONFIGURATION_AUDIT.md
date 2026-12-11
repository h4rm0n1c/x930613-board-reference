# PCIe configuration and evidence audit — 2026-10-17

## Result: CONFIRMED Gen2 x1 and BAR control

The corrected image trained at **5.0 GT/s x1** on the current lane-0 x1 riser.
Root `00:03.0` reported Link Status `0xf012` (Gen2, x1, DLL active, training
clear). Fresh endpoint config independently advertised 5.0 GT/s maximum/x8
and negotiated 5.0 GT/s x1. BAR0 addresses were freshly assigned and the guarded
control capture succeeded: ABI 0.7, control ready. This PCIe-only image has no
DDR service and correctly reports `WAIT_DDR` with memory unavailable.

The exact ABI 0.7 recovery SOF was then reloaded. Scoped re-enumeration,
responsive config and a guarded BAR0 read all passed; the root link returned
to Gen1 x1 (`0xf011`). The Adaptec remained bound to `aacraid` with its
filesystem mounted, bus mastering stayed off, and root runtime power policy
returned to `auto`. DDR was qualifying at the immediate post-load read; a
later guarded read confirmed `READY`, memory enabled, 1,048,573 usable pages
and three bad pages. The allocation ledger is idle with request/result IDs
zero, the DDR window is invalid, and no DDR-DMA error is present.

This closes Gen2 x1 link/control acceptance for this host/card/riser. It does
not establish Gen2 DDR payload integrity/throughput, interrupts, cold boot,
production driver behavior or reset/removal recovery qualification. The exact
physical lane permutation and narrowed x1-HIP failure remain unresolved, but
the proven x8-capable HIP meets the x1 deployment requirement without needing
those issues solved first.

Initial trial preflight also caught stale BARs left by the previous rollback:
hardware BAR0/BAR2 were zero while Linux retained old resource addresses.
The guard refused MMIO. Only the unbound FPGA function was removed/rescanned;
fresh BAR assignment restored safe access before any candidate load. The
earlier claimed restoration had established the link, not application access.
This is why fresh config/BAR agreement is part of the recovery acceptance.

## Confirmed source defect

`PCIE_GEN2=1` previously changed only
`pcie_reconfig_driver_0.gen123_lane_rate_mode_hwtcl`. It left
`DUT.gen123_lane_rate_mode_hwtcl` at `Gen1 (2.5 Gbps)`. The generated
`build/pcie-x1.aujenJ/qsys_generated/synthesis/pcie_x1.v` passes those exact,
different values to the two instances. The installed example named
`ep_g2x1.qsys` has that mismatch too; matching its filename/parameters does
not establish a Gen2-capable endpoint.

**CONFIRMED in installed Stratix V source:** the driver's non-Gen3 branch
holds management write, address and data at zero. It cannot upgrade the HIP
from Gen1 to Gen2. The vendor
[System Settings](https://docs.altera.com/r/docs/683411/current/system-settings)
documentation identifies the HIP Lane Rate parameter as the maximum link
rate. `scripts/build-pcie-x1.sh` now configures both DUT and helper to Gen2.
Its portable emitter regression exercises Gen1/Gen2 at x1/x8 and verifies the
endpoint rate, helper rate, selected width and required Avalon/reconfiguration
widths. No runtime speed-up sequence is invented.

The recovered `pp-sp-reference-design/qsys/system.qsys` likewise sets each
PCIe DUT itself to Gen2, x8 and 128-bit Avalon. Its existing corpus copy has
SHA256 `8a3c726632cd9a79f396818e70ebdb8f9c69f2a517a35b442056c69ca301714e`.
This is **COMMUNITY-CONFIRMED source evidence**, not a measurement on our card.

## Preserve the working width

The physical ABI 0.7 recovery image was built with an **x8 HIP**, Gen1,
64-bit Avalon and ten reconfiguration interfaces. It negotiates x1 through
the user's lane-0 riser. The failed recent candidate used an **x1 HIP**,
Gen1 DUT, Gen2 helper and two reconfiguration interfaces. These are multiple
changes, so its failure cannot isolate a Gen2-rate problem.

The vendor
[lane initialization/reversal guide](https://docs.altera.com/r/docs/683411/current/lane-initialization-and-reversal)
allows an x8 HIP to negotiate x1. Exact physical edge-lane/HIP-channel order
remains **UNKNOWN**. Preserve the proven x8 width and all eight existing
pin assignments while testing an actual Gen2 maximum. Do not reassign pins
or assume lane reversal is the cause without measurements.

## Corrections to prior trial interpretation

- The 12:58:01 UTC archived candidate snapshot contains a timestamp and a
  retained `lspci` identity line, but no responsive endpoint capability dump.
  The follow-up command read `LnkSta` from **root port `00:03.0`**, which
  reported x0. Thus the link-down observation stands, but prior wording
  claiming endpoint config-space x0 and enumeration was incorrect. A retained
  kernel function entry is not proof of a responding endpoint.
- The calibration capture script selected `auto_signaltap_0` for both signal
  sets. The calibration analyzer is `auto_signaltap_1`; its lookup failure is
  explained by the script. It is not evidence of missing calibration hardware.
- `export_data_log` accepts session/instance/signal-set/trigger/log selectors,
  not the hardware/device selectors accepted by `run`.
- Repeated ABI 0.7 SRAM reloads reset the allocator and startup qualification.
  The earlier page/result IDs remain historical measurements; they do not
  describe allocations in the restored image's new session. Its current
  qualification/map/allocation state needs a fresh guarded control read.

## Corrected build

Command: `PLATFORM_PCIE_GEN2=1 PLATFORM_LANE_MASK=x8 bash scripts/build-platform.sh`.
Project: `build/pcie-x1.QDse7B/quartus/platform`.
Logs: `build/platform.RPSccm/` and `build/pcie-gen2-x8-corrected.log`.
The generated system now passes `Gen2 (5.0 Gbps)` to both endpoint and helper,
uses an x8 HIP, 128-bit Avalon and ten transceiver-reconfiguration interfaces.
Board reset wiring and the established PCIe1 pins are unchanged. No SignalTap
is included in this build. Its reviewed volatile trial is recorded above.

`SIM_JOBS=8 make check` passed after the generator fix, including the four
Gen1/Gen2 × x1/x8 emitter regression cases. This was host-only validation.

## Separate volatile-load review

The corrected build completed synthesis, fit, assembly and four-corner STA:
0 errors, 286 warnings; minimum setup +0.325 ns, hold +0.045 ns. An additional
slow-corner detailed-path report has no violated setup/hold/recovery/removal
paths. Worst setup is internal 128-bit PCIe bridge/DMA logic; no debug sampler
is present. Resource use is 7,471 ALMs (4%) and 32 M20Ks (2%). All 41 expected
package-pin assignments match the emitted pin report.

SOF SHA256:
`eaf19a4ad83c0c18f9d5d079a36a4ca4721bd33a4aa8298895c75d0c1de3f21d`.
Generated Qsys SHA256:
`19abbe0b91f75ed2b41e0ac805f2610161c26746d8955ea2c2ff1a514552df48`.

Timing remains **not signed off**. The x8 reserved central channel-4 receive
model has the same absent-master warning as the reviewed Gen1 baseline; its
RX PMA is not instantiated, while central TX/bonding remains timed. The vendor
PMA-testbus filter still fails to match; no extra clock exception was applied
for this positive-slack trial. Missing optional-DDR constraint targets are
absent because this image has no DDR service. Unconstrained external ports are
reserved JTAG TDI/TMS/TDO, asynchronous `pcie1_perst_n`, and LED0. No fabricated
external delay, RX clock or blanket false path is used to claim coverage.

Preflight sees the expected `029070DD` FPGA through the established cable.
FPGA `02:00.0` is unbound and is sole child of `00:03.0`; root runtime policy
is `auto` and state active. Adaptec `01:00.0` remains bound to `aacraid`,
and `<host-storage>` remains mounted from `/dev/sda1`. The lab polling
driver is not registered. Exact ABI 0.7 rollback SOF SHA256 remains
`8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477`.

The reviewed experiment uses only SRAM JTAG `.sof` configuration. Hold only
root `00:03.0` awake, check responsive config and BME off, capture baseline
control, remove its unbound child, and disable that root link during loading.
Restore the exact original Link Control, verify root DLL active/width, rescan
only this root, and require fresh endpoint config before a guarded BAR read.
No driver binding or DMA is allowed. The scripted `finally` restores the exact
ABI 0.7 image, verifies root link/config/control and Adaptec/mount, and returns
the original power policy. A failed recovery keeps the port awake for diagnosis.
No configuration flash, EEPROM or unrelated PCIe root is changed.

Source, exact images, reports and the explicit trial script are preserved at
`<archive>`.
No source revision is asserted for the dirty-tree build.

Next: carry the same true-Gen2/x8-capable PCIe configuration into the composite
DDR platform, review its timing, then repeat the owned-page transfer workflow
at Gen2. Keep QSFP/telemetry/boot/settings and production-driver requirements
open in the whole-card acceptance matrix; a PCIe link milestone does not
replace them.
