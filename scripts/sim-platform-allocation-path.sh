#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
for tool in iverilog vvp verilator; do need "$tool"; done
out=$(build_dir platform-allocation-path)
sources=(
    "$REPO/tests/platform_allocation_path_tb.sv"
    "$REPO/hardware/platform/rtl/platform_control.sv"
    "$REPO/hardware/platform/rtl/platform_supervisor.sv"
    "$REPO/hardware/platform/rtl/platform_events.sv"
    "$REPO/hardware/platform/rtl/ddr_allocation_result_cdc.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_allocation_result_ledger.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_multi_client_memory_service.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_application_client_mux.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_application_memory_service.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_page_allocator.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_page_access_guard.sv"
    "$REPO/hardware/ddr3_bringup/rtl/ddr_bad_page_map.sv"
)
expected='PLATFORM_ALLOCATION_PATH_PASS bar_submit=1 async_clocks=1 not_ready=1 grant=1 idempotent_retry=1 stale_rejected=1 reset_before_grant=1 reset_before_ack=1 owner_frontier=1'
iverilog -g2012 -s platform_allocation_path_tb -o "$out/icarus" "${sources[@]}"
vvp "$out/icarus" | tee "$out/icarus.log"
grep -qx "$expected" "$out/icarus.log" || die 'Platform allocation-path Icarus simulation failed'
verilator --binary -j 8 --timing --top-module platform_allocation_path_tb \
    --Mdir "$out/obj" -o platform_allocation_path "${sources[@]}" \
    >"$out/verilator-build.log" 2>&1 || {
    cat "$out/verilator-build.log"; die 'Platform allocation-path Verilator build failed'
}
"$out/obj/platform_allocation_path" | tee "$out/verilator.log"
grep -qx "$expected" "$out/verilator.log" || die 'Platform allocation-path Verilator simulation failed'
printf 'PASS: BAR allocation commands traverse PCIe/AFI CDC into the real DDR allocator in both simulators\n'
