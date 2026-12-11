#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
for tool in iverilog vvp verilator; do need "$tool"; done
out=$(build_dir platform-runtime-retirement-event)
sources=(
    "$REPO/tests/platform_runtime_retirement_event_tb.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_bad_page_map.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_page_allocator.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_page_access_guard.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_application_memory_service.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_application_client_mux.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_multi_client_memory_service.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_runtime_fault_manager.sv"
    "$REPO/hardware/platform/rtl/platform_event_cdc.sv"
    "$REPO/hardware/platform/rtl/ddr_page_probe_cdc.sv"
    "$REPO/hardware/platform/rtl/platform_control.sv"
    "$REPO/hardware/platform/rtl/platform_supervisor.sv"
    "$REPO/hardware/platform/rtl/platform_events.sv"
)
iverilog -g2012 -s platform_runtime_retirement_event_tb -o "$out/icarus" "${sources[@]}"
vvp "$out/icarus" | tee "$out/icarus.log"
grep -qx 'PLATFORM_RUNTIME_RETIRE_EVENT_PASS page=0x00010 metadata=0x00010202 source=client_dbe clocks=async ack=1' \
    "$out/icarus.log" || die 'Runtime retirement event Icarus test failed'
verilator --binary -j 8 --timing --top-module platform_runtime_retirement_event_tb \
    --Mdir "$out/obj" -o platform_runtime_retirement_event "${sources[@]}" \
    >"$out/verilator-build.log" 2>&1 || {
    cat "$out/verilator-build.log"; die 'Runtime retirement event Verilator build failed';
}
"$out/obj/platform_runtime_retirement_event" | tee "$out/verilator.log"
grep -qx 'PLATFORM_RUNTIME_RETIRE_EVENT_PASS page=0x00010 metadata=0x00010202 source=client_dbe clocks=async ack=1' \
    "$out/verilator.log" || die 'Runtime retirement event Verilator test failed'
printf 'PASS: client DBE response drains, page retires, and event reaches PCIe ABI in both simulators; evidence %s\n' "$out"
