#!/usr/bin/env python3
"""Safely export the indexed DDR bad-page bitmap through experimental ABI 0.4-0.8 BARs."""
import argparse
import hashlib
import importlib.util
import json
import mmap
import os
import re
import struct
import sys
from pathlib import Path

PAGE_COUNT = 1_048_576
BAR_SIZE = 4096
MAP_INDEX = 0x32c
MAP_VALUE = 0x330
BAD_PAGE_COUNT = 0x308
GLOBAL_STATUS = 0x300


def scan_page_map(read32, write32, page_count=PAGE_COUNT, start_page=0):
    """Return an LSB-first bitmap; reject a scan that raced map retirement."""
    if not isinstance(page_count, int) or page_count <= 0:
        raise ValueError("page_count must be positive")
    if not isinstance(start_page, int) or start_page < 0 or start_page + page_count > PAGE_COUNT:
        raise ValueError("page range exceeds the 20-bit DDR page map")
    before = read32(BAD_PAGE_COUNT)
    if before > PAGE_COUNT:
        raise ValueError("bad-page count exceeds map capacity")
    packed = bytearray((page_count + 7) // 8)
    observed_bad = 0
    for relative_page in range(page_count):
        page = start_page + relative_page
        write32(MAP_INDEX, page)
        value = read32(MAP_VALUE)
        if value & ~3:
            raise ValueError(f"reserved map result bits are set at page {page}")
        if value & 2:
            raise TimeoutError(f"DDR bad-page lookup timed out at page {page}")
        if value & 1:
            packed[relative_page >> 3] |= 1 << (relative_page & 7)
            observed_bad += 1
    after = read32(BAD_PAGE_COUNT)
    if after != before:
        raise RuntimeError(f"DDR bad-page count changed during scan ({before} -> {after}); discard and retry")
    if observed_bad > after:
        raise ValueError("scanned range contains more bad pages than the card-wide count")
    if start_page == 0 and page_count == PAGE_COUNT and observed_bad != after:
        raise ValueError("full-map bad-page bits do not match the card-wide count")
    return bytes(packed), before, observed_bad


def load_reader():
    path = Path(__file__).with_name("read-platform-pcie.py")
    spec = importlib.util.spec_from_file_location("platform_pcie_reader", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def capture_map(bdf, start_page, page_count, *, device_root=Path("/sys/bus/pci/devices")):
    reader = load_reader()
    dev = Path(device_root) / bdf.lower()
    base = reader.validate_device(dev, allow_memory_decode_disabled=True)
    _, original_command = reader.config_command(dev)
    if original_command & 4:
        raise ValueError("bus mastering must remain disabled")
    fd = os.open(dev / "resource0", os.O_RDWR | os.O_SYNC)
    changed = False
    mm = None
    original_selector = None
    try:
        if not original_command & 2:
            changed = True
            reader.set_command(dev, original_command | 2)
            _, observed = reader.config_command(dev)
            if observed != original_command | 2 or observed & 4:
                raise ValueError("PCI command changed unexpectedly before BAR access")
        mm = mmap.mmap(fd, BAR_SIZE, flags=mmap.MAP_SHARED,
                       prot=mmap.PROT_READ | mmap.PROT_WRITE)

        def read32(offset):
            if offset not in (GLOBAL_STATUS, BAD_PAGE_COUNT, MAP_INDEX, MAP_VALUE):
                raise ValueError(f"unexpected BAR read offset {offset:#x}")
            return struct.unpack_from("<I", mm, offset)[0]

        def write32(offset, value):
            if offset != MAP_INDEX or not 0 <= value < PAGE_COUNT:
                raise ValueError(f"unexpected BAR write {offset:#x}={value:#x}")
            struct.pack_into("<I", mm, offset, value)

        version = struct.unpack_from("<I", mm, 4)[0]
        if struct.unpack_from("<I", mm, 0)[0] != 0x50544143 or version not in (4, 5, 6, 7, 8):
            raise ValueError(f"expected CATP ABI 0.4 through 0.8, found magic/version {struct.unpack_from('<I', mm, 0)[0]:#x}/{version}")
        health = read32(GLOBAL_STATUS)
        if (health & 0x600) != 0x600 or health & 0x2000:
            raise ValueError("DDR map is not application-ready or platform-fatal")
        original_selector = read32(MAP_INDEX)
        bitmap, total_bad, range_bad = scan_page_map(
            read32, write32, page_count=page_count, start_page=start_page)
        return {
            "bitmap": bitmap,
            "metadata": {
                "bdf": bdf.lower(), "bar0": base, "abi": [0, version],
                "start_page": start_page, "page_count": page_count,
                "card_bad_page_count_before_and_after": total_bad,
                "bad_pages_in_range": range_bad,
                "bit_order": "LSB-first; bit 0 is start_page",
                "bitmap_sha256": hashlib.sha256(bitmap).hexdigest(),
            },
        }
    finally:
        if mm is not None:
            if original_selector is not None:
                struct.pack_into("<I", mm, MAP_INDEX, original_selector)
            mm.close()
        os.close(fd)
        if changed:
            reader.set_command(dev, original_command)
            _, restored = reader.config_command(dev)
            if restored != original_command:
                raise OSError("PCI command register did not restore exactly")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bdf", help="explicit unbound PCIe1 function, e.g. 0000:02:00.0")
    parser.add_argument("--output", type=Path, required=True,
                        help="write packed bitmap bytes (LSB-first)")
    parser.add_argument("--metadata", type=Path,
                        help="write JSON metadata; defaults to OUTPUT.json")
    parser.add_argument("--start-page", type=int, default=0)
    parser.add_argument("--page-count", type=int, default=PAGE_COUNT)
    args = parser.parse_args()
    try:
        if not re.fullmatch(r"[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-7]", args.bdf):
            raise ValueError("invalid PCI BDF")
        result = capture_map(args.bdf, args.start_page, args.page_count)
        args.output.write_bytes(result["bitmap"])
        metadata_path = args.metadata or Path(str(args.output) + ".json")
        metadata_path.write_text(json.dumps(result["metadata"], indent=2) + "\n")
        print(json.dumps(result["metadata"], indent=2))
    except (OSError, ValueError, RuntimeError) as exc:
        parser.exit(1, f"ERROR: {exc}\n")


if __name__ == "__main__":
    main()
