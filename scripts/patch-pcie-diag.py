#!/usr/bin/env python3
"""Expose transceiver calibration/reset/power state for the PCIe1 probe image.

Run after patch-pcie-rx-lock.py, only for PCIE_PROBE=1 builds. Threads a 64-bit
`diag_debug` vector from the Stratix V HIP core wrapper to the Qsys system
port `hip_status_diag_debug`, and exports the alt_xcvr_reconfig busy flag as
`hip_status_reconfig_busy`.

diag_debug bit map (LANES = 8):
  [7:0]   serdes_rx_cal_busy        [15:8]  serdes_tx_cal_busy
  [23:16] serdes_rx_analogreset     [31:24] serdes_xcvr_powerdown
  [39:32] serdes_rx_is_lockedtoref  [41:40] zero
  [42]    serdes_pll_locked         [43]    serdes_tx_analogreset
  [44]    reset_status              [63:45] zero
PIPE signals (powerdown, txdetectrx, phystatus, rxstatus) are dedicated
HIP-to-PCS routes; Quartus cannot tap them into fabric (errors 11193/11216).
"""
from pathlib import Path
import sys


def replace(path: Path, old: str, new: str) -> None:
    source = path.read_text()
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"{path}: expected one match for {old!r}, got {count}")
    path.write_text(source.replace(old, new, 1))


def after(path: Path, anchor: str, text: str) -> None:
    replace(path, anchor, anchor + text)


def patch(root: Path) -> None:
    hip = root / "qsys_generated/synthesis/submodules/altpcie_hip_256_pipen1b.v"
    ast = root / "qsys_generated/synthesis/submodules/altpcie_sv_hip_ast_hwtcl.v"
    avmms = (root / "ip_cores/altera_pcie_sv_hip_avmm/altpcie_sv_hip_avmm_hwtcl.v",
             root / "qsys_generated/synthesis/submodules/altpcie_sv_hip_avmm_hwtcl.v")
    system = root / "qsys_generated/synthesis/pcie_x1.v"

    after(hip, "      output [7:0]         rx_signal_detect_debug,\n",
          "      output [63:0]        diag_debug,\n")
    after(hip, "   wire  [LANES-1:0]                   serdes_rx_signaldetect;\n",
          "   assign diag_debug = {19'd0, reset_status,\n"
          "                        serdes_tx_analogreset, serdes_pll_locked,\n"
          "                        2'd0, serdes_rx_is_lockedtoref[7:0],\n"
          "                        serdes_xcvr_powerdown[7:0], serdes_rx_analogreset[7:0],\n"
          "                        serdes_tx_cal_busy[7:0], serdes_rx_cal_busy[7:0]};\n")

    after(ast, "      output [7:0]         rx_signal_detect_debug,\n",
          "      output [63:0]        diag_debug,\n")
    after(ast, "      .rx_signal_detect_debug                                        "
               "(rx_signal_detect_debug                                             ),//debug\n",
          "      .diag_debug(diag_debug),//debug\n")

    for avmm in avmms:
        after(avmm, "      output  [7:0]                         rx_signal_detect_debug,\n",
              "      output  [63:0]                        diag_debug,\n")
        after(avmm, "      .rx_signal_detect_debug(rx_signal_detect_debug),\n",
              "      .diag_debug(diag_debug),\n")

    after(system, "\t\toutput wire [7:0] hip_status_rx_signal_detect_debug, "
                  "// raw RX signal detect vector\n",
          "\t\toutput wire [63:0] hip_status_diag_debug, // transceiver cal/reset/power state\n"
          "\t\toutput wire hip_status_reconfig_busy, // alt_xcvr_reconfig busy\n")
    after(system, "\twire    [7:0] dut_hip_status_rx_signal_detect_debug;\n",
          "\twire   [63:0] dut_hip_status_diag_debug;\n")
    after(system, "\t\t.rx_signal_detect_debug (dut_hip_status_rx_signal_detect_debug),",
          "\n\t\t.diag_debug           (dut_hip_status_diag_debug),")
    after(system, "\tassign hip_status_rx_signal_detect_debug = "
                  "dut_hip_status_rx_signal_detect_debug;\n",
          "\tassign hip_status_diag_debug = dut_hip_status_diag_debug;\n"
          "\tassign hip_status_reconfig_busy = alt_xcvr_reconfig_0_reconfig_busy_reconfig_busy;\n")


if __name__ == "__main__":
    patch(Path(sys.argv[1]))
