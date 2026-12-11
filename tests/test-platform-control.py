#!/usr/bin/env python3
"""Test the host decoder against the window produced by RTL simulation."""
import importlib.util
import struct
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("control", Path(__file__).resolve().parents[1] /
                                             "scripts/read-platform-control.py")
control = importlib.util.module_from_spec(spec)
spec.loader.exec_module(control)
data = Path(sys.argv[1]).read_bytes()
result = control.decode(data)
assert result["state"] == "ready" and result["memory_enabled"]
assert result["degraded"] and result["bad_pages"] == 2 and result["usable_pages"] == 100
assert result["image_id"] == 0x12345678
assert result["abi"] == [0, 7] and result["events"]["self_test_accepted"] == 0
profile_capture = bytearray(data)
struct.pack_into('<I', profile_capture, 0x104, 2)
struct.pack_into('<IIIII', profile_capture, 0x2c, 0x31414d44, 16, 2032, 0x800, 0x100000)
assert control.decode(profile_capture)['dma_transport_profile'] == {
    'interface': [0, 2], 'native_beat_bytes': 16, 'max_chunk_bytes': 2032,
    'control_native': 0x800, 'host_aperture_bytes': 0x100000}
for offset in range(0x2c, 0x40, 4):
    changed = bytearray(profile_capture)
    struct.pack_into('<I', changed, offset, 0xffffffff)
    try:
        control.decode(changed)
    except ValueError:
        continue
    raise AssertionError('malformed DMA profile accepted')
assert result["ddr_dma_error"] == {"valid": True, "code": 8}
assert result["allocation"] == {
    "service_present": True, "request_pending": False, "request_inflight": False,
    "result_valid": False, "page_valid": False, "request_id": 0,
    "result_id": 0x2a, "result_status": 0, "result_page": 0x12345,
    "rejected_commands": 0}
inflight_capture = bytearray(data)
struct.pack_into("<I", inflight_capture, 0x348, 0x1b)
inflight = control.decode(inflight_capture)["allocation"]
assert inflight == {
    "service_present": True, "page_valid": True, "request_pending": False,
    "request_inflight": True, "result_valid": True, "request_id": 0,
    "result_id": 0x2a, "result_status": 0, "result_page": 0x12345,
    "rejected_commands": 0}
assert result["map_probe"] == {"page": 0, "bad": False, "timed_out": False}
assert result["ddr_dma_window"] == {
    "page": 42, "valid": True, "busy": False, "config_error": False,
    "service_present": True}
assert [c["name"] for c in result["capabilities"] if c["present"]] == ["pcie1", "ddr", "clocks_reset", "events"]
assert result["events"]["count"] > 0
assert result["events"]["head"]["metadata"] == 1
assert result["events"]["head"]["decoded"]["type"] == "platform_health_snapshot"
retirement = control.decode_event({"metadata": 0x00010202, "payload": 0x7c13e})
assert retirement == {"type_code": 2, "type": "ddr_page_retirement",
    "source_code": 2, "source": "ddr", "severity_code": 1,
    "severity": "degraded", "metadata_reserved": 0,
    "page_index": 0x7c13e, "payload_reserved": 0}
malformed_retirement = control.decode_event(
    {"metadata": 0x00010202, "payload": 0x0017c13e})
assert malformed_retirement["page_index"] is None
assert malformed_retirement["payload_reserved"] == 1
legacy_v2 = bytearray(data)
struct.pack_into("<I", legacy_v2, 4, 2)
assert control.decode(legacy_v2)["abi"] == [0, 2]

timeout_capture = bytearray(data)
struct.pack_into("<I", timeout_capture, 0x330, 2)
assert control.decode(timeout_capture)["map_probe"]["timed_out"]

def altered(offset, value):
    changed = bytearray(data)
    struct.pack_into("<I", changed, offset, value)
    return changed

for invalid in (data[:32], altered(0, 0), altered(4, 0x10000), altered(0xc, 8192),
                altered(0x10, 4092), altered(0x14, 33), altered(0x18, 0),
                altered(0x1c, 4092), altered(0x108, 4), altered(0x10c, 0x1000fff0),
                altered(0x10c, 0x00100300), altered(0x10c, 0x00100100),
                altered(0x10c, 0x400), altered(0x110, 1), altered(0x300, 7),
                altered(0x30c, 9), altered(0x24, 0x304), altered(0x18c, 0)):
    try:
        control.decode(invalid)
    except ValueError:
        continue
    raise AssertionError("host accepted malformed control window")
unknown = control.decode(altered(0x170, 0x1234))
assert unknown["capabilities"][-2]["name"] == "unknown"
print("PLATFORM_HOST_PASS rtl_capture malformed_bounds unknown_capability")

qsfp_capture = bytearray(data)
struct.pack_into("<I", qsfp_capture, 4, 8)
for slot, base in ((2, 0x500), (3, 0x540)):
    struct.pack_into("<III", qsfp_capture, 0x104 + slot * 16, 2, 1, (64 << 16) | base)
    struct.pack_into("<III", qsfp_capture, base + 4, 47 if slot == 2 else 79, 1, 0)
    struct.pack_into("<IIIII", qsfp_capture, base + 16, 19, 20, 21, 22, 23)
    struct.pack_into("<II", qsfp_capture, base + 36, 1, 125000000)
qsfp = control.decode(qsfp_capture)["qsfp_diagnostics"]
assert qsfp[0]["valid"] and qsfp[0]["reset_held"] and qsfp[0]["applicability_unverified"]
assert qsfp[0]["raw_words"] == [19, 20, 21, 22, 23]
assert qsfp[1]["timed_out"] and not qsfp[1]["valid"]
assert qsfp[1]["status_clock_hz"] == 125000000
bad = bytearray(qsfp_capture); struct.pack_into("<I", bad, 0x12c, 0)
try: control.decode(bad)
except ValueError: pass
else: raise AssertionError("missing QSFP diagnostic directory accepted")
print("PLATFORM_QSFP_HOST_PASS raw_words explicit_validity candidate_map")

native_capture=bytearray(data)+bytearray(4096)
struct.pack_into("<I",native_capture,4,9)
struct.pack_into("<I",native_capture,12,8192)
for slot,base,length in ((2,0x1000,0x500),(3,0x1500,0x400)):
    struct.pack_into("<III",native_capture,0x104+slot*16,3,1,(length<<16)|base)
native=control.decode(native_capture)
assert native["abi"]==[0,9] and native["qsfp_native"]["mode"]=="raw_pma_qualification"
assert "qsfp_diagnostics" not in native and not native["qsfp_native"]["ethernet_validated"]
for offset,value in ((0x12c,0x10001000),(0x13c,0x10001000),(0x124,2),(12,4096)):
    malformed=bytearray(native_capture);struct.pack_into("<I",malformed,offset,value)
    try: control.decode(malformed)
    except ValueError: pass
    else: raise AssertionError("malformed native directory accepted")
print("PLATFORM_QSFP_NATIVE_HOST_PASS ABI09 distinct_windows raw_mode legacy_inactive malformed_reject")
