#!/usr/bin/env bash
# Build the LED bring-up image: one 125 MHz input and one LED output.
# Build only; this script never programs the card.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
need quartus_sh
# Compile a copy so that Quartus databases never land in the source tree.
work="$REPO/build/led_bringup/project"
rm -rf "$work"; mkdir -p "$work" "$REPO/build/led_bringup/rtl" "$REPO/build/led_bringup/constraints"
cp "$REPO"/hardware/led_bringup/project/led_bringup.{qpf,qsf} "$work/"
cp "$REPO/hardware/led_bringup/rtl/led_bringup.sv" "$REPO/build/led_bringup/rtl/"
cp "$REPO/hardware/led_bringup/constraints/led_bringup.sdc" "$REPO/build/led_bringup/constraints/"
sed -i 's#../../../build/led_bringup/output_files#../output_files#' "$work/led_bringup.qsf"
(cd "$work" && quartus_sh --flow compile led_bringup) \
    >"$REPO/build/led_bringup/compile.log" 2>&1 ||
    { grep '^Error' "$REPO/build/led_bringup/compile.log" >&2; die "LED build failed; see build/led_bringup/compile.log"; }
sof="$REPO/build/led_bringup/output_files/led_bringup.sof"
[[ -s $sof ]] || die 'LED SOF missing'
grep -A2 "Model Setup" "$REPO/build/led_bringup/output_files/led_bringup.sta.summary" | grep -E 'Type|Slack' || true
sha256sum "$sof"
printf 'Build only; no hardware programmed. SOF: %s\n' "$sof"
