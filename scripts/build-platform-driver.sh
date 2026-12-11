#!/usr/bin/env bash
set -euo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/common.sh"

need make
KDIR=${KDIR:-/lib/modules/$(uname -r)/build}
[[ -d "$KDIR" ]] || die "Linux kernel headers unavailable at $KDIR"
OUT=$(build_dir platform-driver)
cp "$REPO/host/linux/catapult-control/catapult_control.c" \
    "$REPO/host/linux/catapult-control/catapult_control_fault.h" \
    "$REPO/host/linux/catapult-control/Makefile" "$OUT/"
make -C "$KDIR" M="$OUT" modules
printf 'Built lab-only PCIe control/event driver (not loaded): %s/catapult_control.ko\n' "$OUT"
