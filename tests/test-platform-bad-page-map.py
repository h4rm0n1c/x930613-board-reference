#!/usr/bin/env python3
"""Host-side tests for the packed bad-page-map reader."""
import importlib.util
import struct
import tempfile
from pathlib import Path

path = Path(__file__).resolve().parents[1] / "scripts/read-platform-bad-page-map.py"
spec = importlib.util.spec_from_file_location("bad_page_map", path)
reader = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reader)


def fake_device(bad_pages, count, mutate_after=None):
    state = {"selected": 0, "reads": 0}

    def read32(offset):
        if offset == reader.BAD_PAGE_COUNT:
            state["reads"] += 1
            if mutate_after is not None and state["reads"] > mutate_after:
                return count + 1
            return count
        if offset == reader.MAP_VALUE:
            return int(state["selected"] in bad_pages)
        raise AssertionError(f"unexpected read {offset:#x}")

    def write32(offset, value):
        assert offset == reader.MAP_INDEX
        state["selected"] = value

    return read32, write32


read32, write32 = fake_device({2, 9}, 2)
bitmap, count, observed = reader.scan_page_map(read32, write32, page_count=10)
assert bitmap == bytes((0x04, 0x02))
assert (count, observed) == (2, 2)

read32, write32 = fake_device({2}, 1, mutate_after=1)
try:
    reader.scan_page_map(read32, write32, page_count=10)
except RuntimeError as error:
    assert "changed during scan" in str(error)
else:
    raise AssertionError("scan accepted a changing bad-page count")

read32, write32 = fake_device({2}, 1)
try:
    reader.scan_page_map(read32, write32, page_count=10, start_page=reader.PAGE_COUNT)
except ValueError:
    pass
else:
    raise AssertionError("scan accepted a page range outside the map")

def timeout_read(offset):
    if offset == reader.BAD_PAGE_COUNT:
        return 0
    if offset == reader.MAP_VALUE:
        return 2
    raise AssertionError(f"unexpected read {offset:#x}")

try:
    reader.scan_page_map(timeout_read, lambda _offset, _value: None, page_count=1)
except TimeoutError as error:
    assert "timed out at page 0" in str(error)
else:
    raise AssertionError("scan treated a timed-out page lookup as healthy")

with tempfile.TemporaryDirectory() as directory:
    dev = Path(directory) / "0000:02:00.0"
    dev.mkdir()
    for name, value in {"vendor": "0x1172", "device": "0x0001", "class": "0xff0000",
                        "resource": "1000 1fff 200\n"}.items():
        (dev / name).write_text(value)
    config = bytearray(20)
    struct.pack_into("<I", config, 0, 0x00011172)
    struct.pack_into("<I", config, 16, 0x1000)
    (dev / "config").write_bytes(config)
    window = bytearray(4096)
    struct.pack_into("<II", window, 0, 0x50544143, 7)
    struct.pack_into("<I", window, reader.GLOBAL_STATUS, 0x600)
    struct.pack_into("<I", window, reader.MAP_INDEX, 3)
    (dev / "resource0").write_bytes(window)
    result = reader.capture_map("0000:02:00.0", 0, 1, device_root=Path(directory))
    assert result["metadata"]["abi"] == [0, 7] and result["bitmap"] == b"\x00"
    assert (dev / "config").read_bytes() == config
    assert (dev / "resource0").read_bytes() == window, "selector not restored"
    struct.pack_into("<I", window, 4, 8)
    (dev / "resource0").write_bytes(window)
    result = reader.capture_map("0000:02:00.0", 0, 1, device_root=Path(directory))
    assert result["metadata"]["abi"] == [0, 8] and result["bitmap"] == b"\x00"
    assert (dev / "config").read_bytes() == config
    assert (dev / "resource0").read_bytes() == window, "ABI8 selector not restored"
    struct.pack_into("<I", window, 4, 9)
    (dev / "resource0").write_bytes(window)
    try:
        reader.capture_map("0000:02:00.0", 0, 1, device_root=Path(directory))
    except ValueError:
        pass
    else:
        raise AssertionError("unknown map ABI accepted")
    assert (dev / "config").read_bytes() == config
    assert (dev / "resource0").read_bytes() == window

print("PLATFORM_BAD_PAGE_MAP_HOST_PASS packing count_bracket bounds timeout ABI_0_8 selector_MSE_restore unknown_ABI_reject")
