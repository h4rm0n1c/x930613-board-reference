#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
for tool in iverilog vvp verilator; do need "$tool"; done
out=$(build_dir platform-events)
sources=("$REPO/tests/platform_events_tb.sv" "$REPO/hardware/platform/rtl/platform_events.sv")
iverilog -g2012 -s platform_events_tb -o "$out/icarus" "${sources[@]}"
vvp "$out/icarus" | tee "$out/icarus.log"
verilator --binary -j 8 --timing --top-module platform_events_tb \
    --Mdir "$out/obj" -o platform_events "${sources[@]}" \
    >"$out/verilator-build.log" 2>&1 || {
    cat "$out/verilator-build.log"; die 'Event queue Verilator build failed';
}
"$out/obj/platform_events" | tee "$out/verilator.log"
printf 'PASS: platform event queue in both simulators; evidence %s\n' "$out"
