#!/usr/bin/env python3
"""Decode an experimental Catapult control-window capture; no hardware access."""
import argparse
import importlib.util
import json
import struct
from pathlib import Path

TYPES = {1: "pcie1", 2: "ddr", 3: "qsfp0", 4: "qsfp1", 5: "telemetry",
         6: "clocks_reset", 7: "settings", 8: "gpio_leds", 9: "events"}
STATES = ["wait_clock", "wait_ddr", "qualify", "ready", "degraded", "failed"]
EVENT_TYPES = {(1, 0): "platform_health_snapshot",
               (2, 2): "ddr_page_retirement"}
EVENT_SOURCES = {0: "platform", 2: "ddr"}
EVENT_SEVERITIES = {0: "information", 1: "degraded",
                    2: "latched_platform_failure"}


def decode_event(event):
    """Add known experimental ABI event semantics while preserving raw words."""
    metadata = event["metadata"]
    event_type = metadata & 0xff
    source = (metadata >> 8) & 0xff
    severity = (metadata >> 16) & 0xff
    metadata_reserved = (metadata >> 24) & 0xff
    decoded = {
        "type_code": event_type,
        "type": EVENT_TYPES.get((event_type, source), "unknown"),
        "source_code": source,
        "source": EVENT_SOURCES.get(source, "unknown"),
        "severity_code": severity,
        "severity": EVENT_SEVERITIES.get(severity, "unknown"),
        "metadata_reserved": metadata_reserved,
    }
    if (event_type, source) == (2, 2):
        decoded["page_index"] = (event["payload"] & 0xfffff
                                 if event["payload"] >> 20 == 0 else None)
        decoded["payload_reserved"] = event["payload"] >> 20
    return decoded


def drain_events(read32, write32, limit=8):
    """Bounded single-consumer polling via driver-owned, ordered MMIO callbacks.

    The caller must exclude device reset and other consumers. This function
    supplies no raw hardware transport and is not a replacement for a driver.
    """
    if not isinstance(limit, int) or not 1 <= limit <= 8:
        raise ValueError("event batch limit must be 1..8")
    expected = {0: 0x50544143, 0xc: 4096, 0x1c: 0x300, 0x24: 0x400, 0x28: 16}
    if read32(4) not in (3, 4):
        raise ValueError("unsupported event control interface")
    if any(read32(offset) != value for offset, value in expected.items()):
        raise ValueError("unsupported event control interface")
    events = []
    for _ in range(limit):
        count = read32(0x30c)
        if not 0 <= count <= 8:
            raise ValueError("event count exceeds queue capacity")
        if count == 0:
            break
        event = dict(zip(("sequence", "timestamp_ticks", "metadata", "payload"),
                         (read32(offset) for offset in (0x400, 0x404, 0x408, 0x40c))))
        event["decoded"] = decode_event(event)
        if read32(0x400) != event["sequence"]:
            raise RuntimeError("event head changed during read; reset or concurrent consumer")
        rejected = read32(0x318)
        write32(0x314, event["sequence"])
        # The read after the posted write must flush it before checking status.
        if read32(0x318) != rejected or (read32(0x30c) and read32(0x400) == event["sequence"]):
            raise RuntimeError("event acknowledgment failed")
        events.append(event)
    return events


def capture_qsfp(read32, write32, logical_port, poll_limit=4096):
    """Explicitly consume one raw PCS diagnostic capture via ordered MMIO.

    Callbacks belong to the exclusive device owner, which must prevent reset
    and other capture writers. No hardware transport is supplied here.
    """
    if type(logical_port) is not int or logical_port not in (0, 1):
        raise ValueError("logical QSFP port must be 0 or 1")
    if type(poll_limit) is not int or not 1 <= poll_limit <= 100000:
        raise ValueError("poll limit must be 1..100000")
    base = 0x500 + logical_port * 64
    directory = 0x120 + logical_port * 16
    expected = {0: 0x50544143, 4: 8, 12: 4096,
                directory: logical_port + 3, directory + 4: 2,
                directory + 8: 1, directory + 12: (64 << 16) | base}
    if any(read32(offset) != value for offset, value in expected.items()):
        raise ValueError("unsupported reset-held QSFP diagnostic interface")
    status = read32(base + 4)
    if status & ~0x7f or status & 15 != 15 or status & (16 | 64):
        raise ValueError("QSFP diagnostic port unavailable; timeout needs reconfiguration")
    sequence = read32(base + 8)
    rejected = read32(base + 12)
    write32(base, 0x534e4150)
    # This ordered read must flush the command before acceptance is inspected.
    status = read32(base + 4)
    accepted = (sequence + 1) & 0xffffffff
    if read32(base + 8) != accepted or read32(base + 12) != rejected:
        raise RuntimeError("QSFP capture was rejected or another writer changed its sequence")
    for _ in range(poll_limit):
        if status & 64:
            raise TimeoutError("QSFP CSR response timed out; reconfigure before another capture")
        if status & 16 == 0:
            break
        status = read32(base + 4)
    else:
        raise TimeoutError("QSFP capture still busy; do not reset or start another capture")
    if status != 47:
        raise RuntimeError("QSFP capture completed without a valid raw snapshot")
    words = [read32(base + 16 + n * 4) for n in range(5)]
    if read32(base + 4) != status or read32(base + 8) != accepted:
        raise RuntimeError("QSFP snapshot changed during read")
    return {"logical_port": logical_port, "capture_sequence": accepted,
            "raw_words": words, "reset_held": True,
            "applicability_unverified": True, "consumes_diagnostics": True}


def capture_temperature(read32, retries=4):
    """Ordered capture via an exclusive, reset-excluding driver owner.

    There is deliberately no raw PCIe transport here. Capability health is
    advisory; the local atomic word determines whether a conversion is valid.
    """
    expected = {0: 0x50544143, 12: 16384, 16: 0x100, 20: 9, 24: 16,
                0x140: 5, 0x144: 1, 0x14c: 0x00402000}
    if any(read32(offset) != value for offset, value in expected.items()):
        raise ValueError("unsupported temperature service directory")
    if read32(4) not in (10, 11):
        raise ValueError("unsupported temperature ABI")
    flags = read32(0x148)
    if flags & ~0xf or not flags & 1 or (flags & 0xc and not flags & 2):
        raise ValueError("invalid temperature capability flags")
    spec = importlib.util.spec_from_file_location("temperature_status", Path(__file__).with_name("temperature-status.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.capture(lambda offset: read32(0x2000 + offset), retries=retries)


def decode_dma_profile(word, capability):
    """PCIe interface 0.2 extends the reserved discovery-header suffix."""
    if capability['interface'] == [0, 1]:
        return None
    if capability['interface'] != [0, 2] or not capability['present'] or capability['length']:
        raise ValueError('unsupported PCIe DMA profile interface')
    magic, beat, chunk, control, aperture = [word(n) for n in range(0x2c, 0x40, 4)]
    if (magic != 0x31414d44 or beat not in (8, 16) or chunk != 127 * beat or
            control != 1 << (11 if beat == 16 else 10) or aperture != 0x100000):
        raise ValueError('invalid PCIe DMA transport profile')
    return dict(interface=[0, 2], native_beat_bytes=beat, max_chunk_bytes=chunk,
                control_native=control, host_aperture_bytes=aperture)


def decode(data):
    def word(offset):
        if offset < 0 or offset % 4 or offset + 4 > len(data):
            raise ValueError("register outside captured window or misaligned")
        return struct.unpack_from("<I", data, offset)[0]

    if len(data) < 64 or word(0) != 0x50544143:
        raise ValueError("not a CATP control window")
    version = word(4)
    if version not in (1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11):
        raise ValueError("unsupported experimental ABI (expected 0.1 through 0.11)")
    header, size, directory, count, stride, status = [word(n) for n in range(8, 32, 4)]
    if header < 64 or header > size or size != (16384 if version >= 10 else 8192 if version == 9 else 4096) or size > len(data):
        raise ValueError("invalid header or window length")
    if directory < header or directory % 4 or not 16 <= stride <= size or stride % 4:
        raise ValueError("invalid directory offset or stride")
    if count > 32 or directory + count * stride > size:
        raise ValueError("capability directory exceeds window")
    status_length = 40 if version >= 3 else (32 if version == 2 else 12)
    if status % 4 or status < directory + count * stride or status + status_length > size:
        raise ValueError("invalid global-status window")
    event_offset, event_length = word(0x24), word(0x28)
    if version == 1 and (event_offset or event_length):
        raise ValueError("event service is not defined in experimental ABI 0.1")
    if version >= 2 and (event_offset != 0x400 or event_length != 16):
        raise ValueError("invalid experimental event window")
    capabilities = []
    seen = set()
    occupied = [(0, header), (directory, directory + count * stride), (status, status + status_length)]
    for index in range(count):
        offset = directory + index * stride
        identity, interface, flags, window = [word(offset + n) for n in (0, 4, 8, 12)]
        kind, instance = identity & 0xffff, identity >> 16
        if (kind, instance) in seen:
            raise ValueError("duplicate capability identity")
        seen.add((kind, instance))
        start, length = window & 0xffff, window >> 16
        if length and (start % 4 or length % 4 or start < header or start + length > size):
            raise ValueError("capability window exceeds control window or is misaligned")
        if length:
            if any(start < end and start + length > begin for begin, end in occupied):
                raise ValueError("overlapping capability window")
            occupied.append((start, start + length))
        elif start:
            raise ValueError("empty capability window has nonzero offset")
        if (flags & 0xe and not flags & 1) or (flags & 0xc and not flags & 2):
            raise ValueError("capability flags claim health without presence/validity")
        capabilities.append({"type": kind, "name": TYPES.get(kind, "unknown"),
            "instance": instance, "interface": [interface >> 16, interface & 0xffff],
            "present": bool(flags & 1), "valid": bool(flags & 2),
            "ready": bool(flags & 4), "degraded": bool(flags & 8),
            "offset": start, "length": length})
    health = word(status)
    state = health & 7
    if state >= len(STATES):
        raise ValueError("invalid startup state")
    events = None
    if version >= 2:
        queued = word(status + 12)
        if queued > 8:
            raise ValueError("event count exceeds queue capacity")
        event_caps = [c for c in capabilities if c["type"] == 9 and c["instance"] == 0]
        if len(event_caps) != 1 or event_caps[0]["offset"] != event_offset or event_caps[0]["length"] != 16:
            raise ValueError("event directory/header disagree")
        events = {"count": queued, "dropped": word(status + 16),
            "rejected_acknowledgments": word(status + 24), "next_sequence": word(status + 28),
            "head": {"sequence": word(event_offset), "timestamp_ticks": word(event_offset + 4),
                "metadata": word(event_offset + 8), "payload": word(event_offset + 12)} if queued else None}
        if events["head"] is not None:
            events["head"]["decoded"] = decode_event(events["head"])
        if version >= 3:
            events["self_test_accepted"] = word(status + 36)
    result = {"abi": [0, version], "image_id": word(0x20), "state": STATES[state],
        "failure_code": (health >> 4) & 15,
        "control_ready": bool(health & 0x100), "application_ready": bool(health & 0x200),
        "memory_enabled": bool(health & 0x400), "degraded": bool(health & 0x800),
        "thermal_inhibit": bool(health & 0x1000), "platform_failed": bool(health & 0x2000),
        "usable_pages": word(status + 4), "bad_pages": word(status + 8),
        "capabilities": capabilities, "events": events}
    pcie = [c for c in capabilities if c['type'] == 1 and c['instance'] == 0]
    if pcie and pcie[0]['interface'] == [0, 2]:
        result['dma_transport_profile'] = decode_dma_profile(word, pcie[0])
    if version >= 4:
        result["map_probe"] = {"page": word(0x32c),
                               "bad": bool(word(0x330) & 1),
                               "timed_out": bool(word(0x330) & 2)}
    if version >= 5:
        window = word(0x334)
        window_status = word(0x338)
        result["ddr_dma_window"] = {
            "page": window & 0xfffff,
            "valid": bool(window & (1 << 20)),
            "busy": bool(window_status & 4),
            "config_error": bool(window_status & 2),
        }
        if version >= 7:
            result["ddr_dma_window"]["service_present"] = bool(window_status & 8)
    if version >= 6:
        allocation_status = word(0x348)
        result["allocation"] = {
            "service_present": bool(allocation_status & 1),
            "page_valid": bool(allocation_status & 2),
            "request_pending": bool(allocation_status & 4),
            "request_inflight": bool(allocation_status & 8),
            "result_valid": bool(allocation_status & 16),
            "request_id": word(0x340),
            "result_id": word(0x34c),
            "result_status": word(0x350) & 3,
            "result_page": word(0x354) & 0xfffff,
            "rejected_commands": word(0x35c),
        }
    if version >= 7:
        dma_status = word(0x360)
        result["ddr_dma_error"] = {
            "valid": bool(dma_status & 0x10),
            "code": dma_status & 0xf,
        }
    if version == 8 or (version == 10 and any(c["type"] == 3 and c["present"] and c["interface"] == [0, 2] for c in capabilities)):
        result["qsfp_diagnostics"] = []
        for kind, base in ((3, 0x500), (4, 0x540)):
            caps = [c for c in capabilities if c["type"] == kind and c["instance"] == 0]
            if len(caps) != 1 or caps[0]["offset"] != base or caps[0]["length"] != 64:
                raise ValueError("invalid QSFP diagnostic directory")
            flags = word(base + 4)
            result["qsfp_diagnostics"].append({
                "logical_port": kind - 3,
                "present": bool(flags & 1), "reset_held": bool(flags & 2),
                "applicability_unverified": bool(flags & 4),
                "consumes_diagnostics": bool(flags & 8),
                "busy": bool(flags & 16), "valid": bool(flags & 32),
                "timed_out": bool(flags & 64),
                "capture_sequence": word(base + 8), "rejected_commands": word(base + 12),
                "raw_words": [word(base + 16 + n * 4) for n in range(5)],
                "candidate_map_revision": word(base + 36),
                "status_clock_hz": word(base + 40),
            })
    if version == 9 or (version == 10 and any(c["type"] == 3 and c["present"] and c["interface"] == [0, 3] for c in capabilities)):
        for kind, base, length in ((3, 0x1000, 0x500), (4, 0x1500, 0x400)):
            caps = [c for c in capabilities if c["type"] == kind and c["instance"] == 0]
            if (len(caps) != 1 or caps[0]["interface"] != [0, 3] or
                    caps[0]["offset"] != base or caps[0]["length"] != length):
                raise ValueError("invalid native QSFP directory")
        result["qsfp_native"] = {"mode": "raw_pma_qualification", "base": 0x1000,
                                 "logical_lanes": 8, "requires_explicit_capture": True,
                                 "ethernet_validated": False}
    if version == 11:
        for kind, base, length in ((3, 0x1000, 0x500), (4, 0x1500, 0x400)):
            caps = [c for c in capabilities if c["type"] == kind and c["instance"] == 0]
            if (len(caps) != 1 or caps[0]["interface"] != [0, 4] or
                    caps[0]["offset"] != base or caps[0]["length"] != length):
                raise ValueError("invalid packet QSFP directory")
        result["qsfp_packets"] = {"mode": "independent_baser_lanes", "base": 0x1000,
                                  "logical_lanes": 8, "requires_explicit_capture": True,
                                  "ethernet_validated": False}
    if version >= 10:
        sensors = [c for c in capabilities if c["type"] == 5 and c["instance"] == 0]
        if (len(sensors) != 1 or not sensors[0]["present"] or sensors[0]["interface"] != [0, 1] or
                sensors[0]["offset"] != 0x2000 or sensors[0]["length"] != 64):
            raise ValueError("invalid temperature directory")
        result["temperature"] = {"base": 0x2000, "length": 64,
                                 "requires_ordered_capture": True, "power_measurement": False}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture", type=Path, help="captured experimental control window (4096, 8192 or 16384 bytes)")
    args = parser.parse_args()
    try:
        print(json.dumps(decode(args.capture.read_bytes()), indent=2))
    except (OSError, ValueError) as exc:
        parser.exit(1, f"ERROR: {exc}\n")


if __name__ == "__main__":
    main()
