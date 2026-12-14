#!/usr/bin/env bash
# Reproducible PCIe1 platform-control integration; build only, never program.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
for tool in qsys-generate quartus_sh gcc python3; do need "$tool"; done
[[ ${PLATFORM_QSFP_DIAGNOSTICS:-0} == 0 ]] || die 'QSFP diagnostics require the composite catapult-diag-qsfp-build target'
[[ ${PLATFORM_TEMPERATURE:-0} == 0 ]] || die 'Temperature requires the composite build with CATAPULT_TEMPERATURE=1'
[[ ${PLATFORM_DDR_DMA_TARGET:-0} == 0 ]] || die 'PLATFORM_DDR_DMA_TARGET is disabled in this release: the DMA platform was composed by an unpublished builder'
[[ ${PLATFORM_PCIE_LINK_PROBE:-0} == 0 ]] || die 'PLATFORM_PCIE_LINK_PROBE is disabled in this release: its SignalTap file is not published'
logdir=$(build_dir platform)
platform_gen2=${PLATFORM_PCIE_GEN2:-1}
case "$platform_gen2" in
    0|1) ;;
    *) die 'PLATFORM_PCIE_GEN2 must be 0 or 1' ;;
esac
if [[ ${PLATFORM_PCIE_LINK_PROBE:-0} == 1 ]]; then need quartus_stp; fi
PCIE_INVENTORY=1 PCIE_LANE_MASK="${PLATFORM_LANE_MASK:-x8}" PCIE_GEN2="$platform_gen2" \
    PCIE_GENERATE_ONLY=1 bash "$REPO/scripts/build-pcie-x1.sh" \
    >"$logdir/base-generation.log" 2>&1
out=$(sed -n 's/^PCIe Qsys generation complete: //p' "$logdir/base-generation.log" | tail -n 1)
[[ -s "$out/pcie_x1.qsys" ]] || die "Inventory Qsys generation failed; see $logdir/base-generation.log"
cp "$out/pcie_x1.qsys" "$out/inventory-baseline.qsys"
python3 "$REPO/scripts/generate-platform-qsys.py" "$out/pcie_x1.qsys"
# The baseline diagnostic helper patches its local AVMM HDL copy. Restore that
# build-local copy before regenerating, then apply the diagnostic patch once.
cp "$QUARTUS_ROOTDIR/../ip/altera/altera_pcie/altera_pcie_sv_hip_avmm/altpcie_sv_hip_avmm_hwtcl.v" \
    "$out/ip_cores/altera_pcie_sv_hip_avmm/altpcie_sv_hip_avmm_hwtcl.v"
"$QUARTUS_ROOTDIR/sopc_builder/bin/ip-make-ipx" \
    --source-directory="$REPO/hardware/platform/ip" \
    --output="$out/platform-components.ipx" --thorough-descent \
    >"$logdir/platform-catalog.log" 2>&1
if grep -q 'Error:' "$logdir/platform-catalog.log"; then
    cat "$logdir/platform-catalog.log"; die 'Platform catalog registration failed';
fi
qsys-generate "$out/pcie_x1.qsys" --synthesis=VERILOG \
    --output-directory="$out/qsys_generated" \
    --search-path="$out/ip_cores,$out/platform-components.ipx,$" \
    >"$logdir/platform-generation.log" 2>&1 || {
    tail -60 "$logdir/platform-generation.log"; die 'Platform Qsys generation failed';
}
# Preserve the same explicit HIP status aliases used by the baseline generator.
python3 - "$out/qsys_generated/synthesis/pcie_x1.v" <<'PY'
import sys
from pathlib import Path
p=Path(sys.argv[1]); s=p.read_text()
if s.count('endmodule') != 1:
    raise SystemExit('Unexpected generated top-level structure')
aliases='\n\tassign hip_status_ltssmstate = dut_hip_status_ltssmstate;\n\tassign hip_status_lane_act = dut_hip_status_lane_act;\n\tassign hip_status_dlup = dut_hip_status_dlup;\n'
p.write_text(s.replace('endmodule', aliases+'endmodule'))
PY
python3 "$REPO/scripts/patch-pcie-rx-lock.py" "$out"
cp "$REPO/hardware/board_inventory/project/pcie1_inventory.qsf" "$out/quartus/platform.qsf"
cat "$REPO/hardware/platform/project/platform_overrides.qsf" >>"$out/quartus/platform.qsf"
# PCIe Hard IP: x0 (default) is the full-slot link path, which holds
# Gen2 x8 on our card with the card transceiver settings (CATAPULT_PCIE_XCVR=card);
# CATAPULT_PCIE_XCVR=quartus keeps the Quartus defaults (trained Gen2 x2 once).
# x202 reproduces images built before 2026-11-10.
pcie_hip=${CATAPULT_PCIE_HIP:-x0}
pcie_xcvr=${CATAPULT_PCIE_XCVR:-card}
case "$pcie_xcvr" in card|quartus) ;; *) die 'CATAPULT_PCIE_XCVR must be card or quartus' ;; esac
case "$pcie_hip" in
    x0) python3 "$REPO/scripts/pcie-hip-x0.py" --xcvr="$pcie_xcvr" "$out/quartus/platform.qsf" ;;
    x202) ;;
    *) die 'CATAPULT_PCIE_HIP must be x0 or x202' ;;
esac
case ${PLATFORM_PCIE_LINK_PROBE:-0} in
    0) ;;
    1) cat "$REPO/hardware/platform/project/link_probe.qsf" >>"$out/quartus/platform.qsf" ;;
    *) die 'PLATFORM_PCIE_LINK_PROBE must be 0 or 1' ;;
esac
if [[ ${PLATFORM_LANE_MASK:-x8} == x1 ]]; then
    python3 - "$out/quartus/platform.qsf" <<'PY'
import re
import sys
from pathlib import Path

qsf = Path(sys.argv[1])
lines = qsf.read_text().splitlines()
keep = [line for line in lines if not re.search(
    r'-to "pcie1_(?:rx|tx)\[[1-7]\](?:\(n\))?"\s*$', line)]
qsf.write_text("\n".join(keep) +
               '\nset_global_assignment -name VERILOG_MACRO "CATAPULT_PCIE1_X1=1"\n')
PY
fi
cat >"$out/quartus/platform.qpf" <<'EOF'
QUARTUS_VERSION = "25.1"
PROJECT_REVISION = "platform"
EOF
if [[ ${PLATFORM_DDR_DMA_TARGET:-0} == 1 ]]; then
    printf '%s\n' 'set_global_assignment -name VERILOG_MACRO "CATAPULT_DDR_DMA_TARGET=1"' \
        >>"$out/quartus/platform.qsf"
fi
if [[ ${PLATFORM_PCIE_LINK_PROBE:-0} == 1 ]]; then
    cp "$REPO/hardware/platform/project/pcie_gen2_startup.stp" \
        "$out/quartus/pcie_gen2_startup.stp"
    if ! (cd "$out/quartus" && quartus_stp platform --rev=platform \
        --stp_file=pcie_gen2_startup.stp --enable) >"$logdir/signaltap.log" 2>&1; then
        tail -40 "$logdir/signaltap.log" >&2
        die "SignalTap setup failed; see $logdir/signaltap.log"
    fi
fi
printf 'Platform project: %s\nGeneration logs: %s\n' "$out/quartus/platform" "$logdir"
if [[ ${PLATFORM_GENERATE_ONLY:-0} == 1 ]]; then exit 0; fi
# Only the X202 HIP needs the upstream second-HIP placement shim.
preload=
if [[ "$pcie_hip" == x202 ]]; then
    shim_source=${SV_SECOND_PCIE_HIP_SHIM:-}  # community preload_me.c; see DEPENDENCIES.md
    [[ -s "$shim_source" ]] || die 'Missing established PCIe1 placement shim'
    gcc -shared -fPIC -o "$out/preload_me.so" "$shim_source"
    preload="$out/preload_me.so"
fi
if ! LD_PRELOAD="$preload" quartus_sh --flow compile "$out/quartus/platform" -c platform \
    >"$logdir/compile.log" 2>&1; then
    grep '^Error' "$logdir/compile.log" >&2
    die "Platform compile failed; see $logdir/compile.log"
fi
tail -20 "$logdir/compile.log"
[[ -s "$out/quartus/platform.sof" ]] || die 'Platform SOF missing'
sha256sum "$out/quartus/platform.sof"
printf 'Build only; no hardware programmed. SOF: %s\n' "$out/quartus/platform.sof"
