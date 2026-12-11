#!/usr/bin/env bash
# Registered command FIFO and queue accounting; no EDA compile or hardware.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
for tool in iverilog vvp verilator; do need "$tool"; done
out=$(build_dir dma-host-pipeline)
sources=("$REPO/tests/dma_host_pipeline_tb.sv" "$REPO/hardware/platform/rtl/dma_host_pipeline.sv")
sha256sum "${sources[@]}" > "$out/input.sha256"
for width in 64 128; do
    iverilog -g2012 -s dma_host_pipeline_tb -Pdma_host_pipeline_tb.DATA_WIDTH="$width" \
        -o "$out/icarus-$width" "${sources[@]}"
    vvp "$out/icarus-$width" > "$out/icarus-$width.log"
    verilator --binary -j 8 --timing --top-module dma_host_pipeline_tb \
        -GDATA_WIDTH="$width" --Mdir "$out/obj-$width" -o pipeline \
        "${sources[@]}" > "$out/verilator-build-$width.log" 2>&1 || {
        cat "$out/verilator-build-$width.log"; die 'Host pipeline Verilator build failed';
    }
    "$out/obj-$width/pipeline" > "$out/verilator-$width.log"
    for log in "$out/icarus-$width.log" "$out/verilator-$width.log"; do
        cat "$log"
        grep -q "DMA_HOST_PIPELINE_PASS width=$width " "$log" || die 'Host pipeline checks failed'
    done
done
printf 'Evidence: %s\n' "$out"
