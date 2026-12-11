#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
for tool in iverilog vvp verilator python3; do need "$tool"; done
out=$(build_dir platform-control)
sources=("$REPO/tests/platform_control_tb.sv"
    "$REPO/hardware/platform/rtl/platform_control.sv"
    "$REPO/hardware/platform/rtl/platform_supervisor.sv"
    "$REPO/hardware/platform/rtl/platform_events.sv")
iverilog -g2012 -s platform_control_tb -o "$out/icarus" "${sources[@]}"
vvp "$out/icarus" +capture="$out/icarus.bin" | tee "$out/icarus.log"
python3 "$REPO/tests/test-platform-control.py" "$out/icarus.bin"
verilator --binary -j 8 --timing --top-module platform_control_tb \
    --Mdir "$out/obj" -o platform_control "${sources[@]}" \
    >"$out/verilator-build.log" 2>&1 || {
    cat "$out/verilator-build.log"; die 'Platform control Verilator build failed';
}
"$out/obj/platform_control" +capture="$out/verilator.bin" | tee "$out/verilator.log"
python3 "$REPO/tests/test-platform-control.py" "$out/verilator.bin"
cmp "$out/icarus.bin" "$out/verilator.bin"
iverilog -g2012 -s platform_control_tb -Pplatform_control_tb.DMA_SERVICE_PRESENT=0 \
    -o "$out/absent-icarus" "${sources[@]}"
vvp "$out/absent-icarus" | tee "$out/absent-icarus.log"
verilator --binary -j 8 --timing --top-module platform_control_tb \
    -GDMA_SERVICE_PRESENT=0 --Mdir "$out/absent-obj" -o absent_control \
    "${sources[@]}" >"$out/absent-verilator-build.log" 2>&1 || {
    cat "$out/absent-verilator-build.log"; die 'Absent DMA control Verilator build failed';
}
"$out/absent-obj/absent_control" | tee "$out/absent-verilator.log"
for log in "$out/absent-icarus.log" "$out/absent-verilator.log"; do
    grep -qx 'PLATFORM_DMA_ABSENT_PASS memory_ready=1 presence=0 selector_rejected=1' \
        "$log" || die 'Absent target was advertised or its selector accepted'
done

# Read-only DMA discovery is independent of the selected global ABI. Exercise
# combined packet/temperature discovery and suppression when DMA is absent.
for profile in 8:1 16:1 16:0; do
    beat=${profile%:*}; present=${profile#*:}
    tag="dma-profile-$beat-$present"
    iverilog -g2012 -s platform_control_tb \
        -Pplatform_control_tb.DMA_PROFILE_BYTES="$beat" \
        -Pplatform_control_tb.DMA_SERVICE_PRESENT="$present" \
        -Pplatform_control_tb.QSFP_PACKETS_PRESENT=1 -Pplatform_control_tb.TEMPERATURE_PRESENT=1 \
        -o "$out/$tag-icarus" "${sources[@]}"
    vvp "$out/$tag-icarus" >"$out/$tag-icarus.log"
    verilator --binary -j 8 --timing --top-module platform_control_tb \
        -GDMA_PROFILE_BYTES="$beat" "-GDMA_SERVICE_PRESENT=1'b$present" \
        -GQSFP_PACKETS_PRESENT=1 -GTEMPERATURE_PRESENT=1 \
        --Mdir "$out/$tag-obj" -o profile-control "${sources[@]}" \
        >"$out/$tag-verilator-build.log" 2>&1 || {
        cat "$out/$tag-verilator-build.log"; die 'DMA profile discovery build failed';
    }
    "$out/$tag-obj/profile-control" >"$out/$tag-verilator.log"
    for log in "$out/$tag-icarus.log" "$out/$tag-verilator.log"; do
        cat "$log"
        grep -qx "PLATFORM_DMA_PROFILE_PASS beat_bytes=$beat present=$present readonly=1" "$log" || die 'DMA profile discovery failed'
    done
done
printf 'PASS: platform control and host decoder in both simulators; evidence %s\n' "$out"

iverilog -g2012 -s platform_control_tb -Pplatform_control_tb.QSFP_SERVICE_PRESENT=1 \
    -o "$out/qsfp-icarus" "${sources[@]}"
vvp "$out/qsfp-icarus" | tee "$out/qsfp-icarus.log"
verilator --binary -j 8 --timing --top-module platform_control_tb \
    -GQSFP_SERVICE_PRESENT=1 --Mdir "$out/qsfp-obj" -o qsfp_control \
    "${sources[@]}" >"$out/qsfp-verilator-build.log" 2>&1 || {
    cat "$out/qsfp-verilator-build.log"; die 'QSFP diagnostic control build failed';
}
"$out/qsfp-obj/qsfp_control" | tee "$out/qsfp-verilator.log"
for log in "$out/qsfp-icarus.log" "$out/qsfp-verilator.log"; do
    grep -q '^PLATFORM_QSFP_PASS ' "$log" || die 'QSFP control contract failed'
done

iverilog -g2012 -s platform_control_tb -Pplatform_control_tb.QSFP_NATIVE_PRESENT=1 \
    -o "$out/native-icarus" "${sources[@]}"
vvp "$out/native-icarus" | tee "$out/native-icarus.log"
verilator --binary -j 8 --timing --top-module platform_control_tb \
    -GQSFP_NATIVE_PRESENT=1 --Mdir "$out/native-obj" -o native_control \
    "${sources[@]}" >"$out/native-verilator-build.log" 2>&1 || {
    cat "$out/native-verilator-build.log"; die 'Native QSFP discovery build failed';
}
"$out/native-obj/native_control" | tee "$out/native-verilator.log"
for log in "$out/native-icarus.log" "$out/native-verilator.log"; do
    grep -qx 'PLATFORM_QSFP_NATIVE_PASS ABI09 larger_window distinct_capabilities legacy_inactive' "$log" || die 'Native QSFP discovery contract failed'
done

for mode in none native diagnostics packets; do
    qsfp_parameters=()
    verilator_parameters=()
    if [[ "$mode" == native ]]; then
        qsfp_parameters=(-Pplatform_control_tb.QSFP_NATIVE_PRESENT=1)
        verilator_parameters=(-GQSFP_NATIVE_PRESENT=1)
    elif [[ "$mode" == packets ]]; then
        qsfp_parameters=(-Pplatform_control_tb.QSFP_PACKETS_PRESENT=1)
        verilator_parameters=(-GQSFP_PACKETS_PRESENT=1)
    elif [[ "$mode" == diagnostics ]]; then
        qsfp_parameters=(-Pplatform_control_tb.QSFP_SERVICE_PRESENT=1)
        verilator_parameters=(-GQSFP_SERVICE_PRESENT=1)
    fi
    iverilog -g2012 -s platform_control_tb -Pplatform_control_tb.TEMPERATURE_PRESENT=1 \
        "${qsfp_parameters[@]}" -o "$out/temperature-$mode-icarus" "${sources[@]}"
    vvp "$out/temperature-$mode-icarus" | tee "$out/temperature-$mode-icarus.log"
    verilator --binary -j 8 --timing --top-module platform_control_tb \
        -GTEMPERATURE_PRESENT=1 "${verilator_parameters[@]}" --Mdir "$out/temperature-$mode-obj" \
        -o temperature_control "${sources[@]}" >"$out/temperature-$mode-verilator-build.log" 2>&1 || {
        cat "$out/temperature-$mode-verilator-build.log"; die 'Temperature discovery build failed';
    }
    "$out/temperature-$mode-obj/temperature_control" | tee "$out/temperature-$mode-verilator.log"
    for log in "$out/temperature-$mode-icarus.log" "$out/temperature-$mode-verilator.log"; do
        grep -qx 'PLATFORM_TEMPERATURE_PASS ABI010 window discovery invalidation coexistence' "$log" || die 'Temperature discovery failed'
    done
done
