#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
for tool in iverilog vvp verilator; do need "$tool"; done
out=$(build_dir platform-event-cdc)
sources=("$REPO/tests/platform_event_cdc_tb.sv"
    "$REPO/hardware/platform/rtl/platform_event_cdc.sv")
iverilog -g2012 -s platform_event_cdc_tb -o "$out/icarus" "${sources[@]}"
vvp "$out/icarus" | tee "$out/icarus.log"
grep -qx 'PLATFORM_EVENT_CDC_PASS records=10 mailbox_hold=1 ordering=1 reset_drop=1' \
    "$out/icarus.log" || die 'Platform event CDC Icarus test failed'
verilator --binary -j 8 --timing --top-module platform_event_cdc_tb \
    --Mdir "$out/obj" -o platform_event_cdc "${sources[@]}" \
    >"$out/verilator-build.log" 2>&1 || {
    cat "$out/verilator-build.log"; die 'Platform event CDC Verilator build failed';
}
"$out/obj/platform_event_cdc" | tee "$out/verilator.log"
grep -qx 'PLATFORM_EVENT_CDC_PASS records=10 mailbox_hold=1 ordering=1 reset_drop=1' \
    "$out/verilator.log" || die 'Platform event CDC Verilator test failed'
printf 'PASS: asynchronous platform event mailbox ordering and backpressure in both simulators; evidence %s\n' "$out"
