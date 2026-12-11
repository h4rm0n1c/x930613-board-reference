#!/usr/bin/env python3
"""Expose PCIe link and RX-lane diagnostics through the generated wrapper."""
from pathlib import Path
import sys
import re


def replace(path: Path, old: str, new: str) -> None:
    source = path.read_text()
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"{path}: expected one match for {old!r}, got {count}")
    path.write_text(source.replace(old, new, 1))


def replace_pattern(path: Path, pattern: str, transform) -> None:
    source = path.read_text()
    matches = list(re.finditer(pattern, source, re.MULTILINE))
    if len(matches) != 1:
        raise SystemExit(f"{path}: expected exactly one structural match, got {len(matches)}")
    path.write_text(re.sub(pattern, transform, source, count=1, flags=re.MULTILINE))


def extend_system_status_ports(path: Path) -> None:
    replace_pattern(path,
            r"^[ \t]*output\s+wire\s+\[4:0\]\s+hip_status_ltssmstate,[^\n]*\n",
            lambda match: match.group(0) +
            "\t\toutput wire [7:0] hip_status_rx_lock_debug, // raw RX CDR lock vector\n"
            "\t\toutput wire [7:0] hip_status_rx_signal_detect_debug, // raw RX signal detect vector\n")


def patch(root: Path) -> None:
    paths = {
        "hip": root / "qsys_generated/synthesis/submodules/altpcie_hip_256_pipen1b.v",
        "ast": root / "qsys_generated/synthesis/submodules/altpcie_sv_hip_ast_hwtcl.v",
        "avmm": root / "ip_cores/altera_pcie_sv_hip_avmm/altpcie_sv_hip_avmm_hwtcl.v",
        "avmm_generated": root / "qsys_generated/synthesis/submodules/altpcie_sv_hip_avmm_hwtcl.v",
        "system": root / "qsys_generated/synthesis/pcie_x1.v",
    }

    # Capture the raw CDR data-lock flag for physical lane zero.
    replace(paths["hip"],
            "      output                serdes_pll_locked,\n",
            "      output                serdes_pll_locked,\n"
            "      output [7:0]         rx_lock_debug,\n"
            "      output [7:0]         rx_signal_detect_debug,\n")
    replace(paths["hip"],
            "   wire  [LANES-1:0]                   serdes_rx_is_lockedtodata;\n",
            "   wire  [LANES-1:0]                   serdes_rx_is_lockedtodata;\n"
            "   assign rx_lock_debug = serdes_rx_is_lockedtodata;\n"
            "   assign rx_signal_detect_debug = serdes_rx_signaldetect;\n")

    # Thread the diagnostic through the installed Stratix V wrappers.
    replace(paths["ast"],
            "      output [4 : 0]        ltssmstate,\n",
            "      output [4 : 0]        ltssmstate,\n"
            "      output [7:0]         rx_lock_debug,\n"
            "      output [7:0]         rx_signal_detect_debug,\n")
    replace(paths["ast"],
            "      .ltssmstate                                                     (ltssmstate                                                          ),//output [4 : 0]\n",
            "      .ltssmstate                                                     (ltssmstate                                                          ),//output [4 : 0]\n"
            "      .rx_lock_debug                                                  (rx_lock_debug                                                       ),//debug\n"
            "      .rx_signal_detect_debug                                        (rx_signal_detect_debug                                             ),//debug\n")
    for avmm_path in (paths["avmm"], paths["avmm_generated"]):
        # Quartus 25.1's Stratix V AVMM wrapper declares dlup but forces its
        # top-level output low and leaves the actual HIP status output open. Route
        # the real status through so software can distinguish an active LTSSM from
        # the Data Link Control/Management state.
        replace(avmm_path,
                " assign dlup         = 1'b0;\n",
                "")
        replace(avmm_path,
                "      .dlup(),\n",
                "      .dlup(dlup),\n")
        replace(avmm_path,
                "      output  [3:0]                          lane_act         ,\n",
                "      output  [3:0]                          lane_act         ,\n"
                "      output  [7:0]                         rx_lock_debug    ,\n"
                "      output  [7:0]                         rx_signal_detect_debug,\n")
        replace(avmm_path,
                "      .lane_act(lane_act),\n      .ltssmstate(ltssmstate),\n",
                "      .lane_act(lane_act),\n      .ltssmstate(ltssmstate),\n"
                "      .rx_lock_debug(rx_lock_debug),\n"
                "      .rx_signal_detect_debug(rx_signal_detect_debug),\n")

    # Qsys does not model this added vendor-IP output, so extend its generated
    # system wrapper directly and alias the component output to the module port.
    p = paths["system"]
    extend_system_status_ports(p)
    replace(p,
            "\twire    [4:0] dut_hip_status_ltssmstate;",
            "\twire    [7:0] dut_hip_status_rx_lock_debug;\n"
            "\twire    [7:0] dut_hip_status_rx_signal_detect_debug;\n"
            "\twire    [4:0] dut_hip_status_ltssmstate;")
    replace(p,
            "\t\t.ltssmstate           (dut_hip_status_ltssmstate),",
            "\t\t.ltssmstate           (dut_hip_status_ltssmstate),\n"
            "\t\t.rx_lock_debug        (dut_hip_status_rx_lock_debug),\n"
            "\t\t.rx_signal_detect_debug (dut_hip_status_rx_signal_detect_debug),")
    replace(p,
            "\tassign hip_status_ltssmstate = dut_hip_status_ltssmstate;\n",
            "\tassign hip_status_ltssmstate = dut_hip_status_ltssmstate;\n"
            "\tassign hip_status_rx_lock_debug = dut_hip_status_rx_lock_debug;\n"
            "\tassign hip_status_rx_signal_detect_debug = dut_hip_status_rx_signal_detect_debug;\n")


if __name__ == "__main__":
    patch(Path(sys.argv[1]))
