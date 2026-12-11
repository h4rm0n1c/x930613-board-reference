#!/usr/bin/env python3
"""Explicitly opted-in PCIe-to-DDR lab workflow, with exact aperture profiles.

Default and --plan paths do not access sysfs, config space, BARs, or VFIO.
Any uncertain child result leaves vfio-pci bound and the upstream port awake
for operator-led recovery; there is deliberately no unconditional finally block.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys

BDF = "0000:02:00.0"
ROOT_BDF = "0000:00:03.0"
VENDOR, DEVICE = 0x1172, 0x0001
MEMORY = 0x0002
BUS_MASTER = 0x0004
BAR_LAYOUT = ((0, 0x10, 0x1000), (2, 0x18, 0x8000))
MAX_REPEAT = 8
MAX_ISOLATION_PAGES = 8
MAX_SUSTAINED_ITERATIONS = 128
cancel_signal = 0
active_child = None


def plan(control_bytes=4096):
    print("PCIe-to-DDR repeat workflow plan (no hardware access):")
    print(f"  endpoint {BDF} ({VENDOR:04x}:{DEVICE:04x}), sole child of {ROOT_BDF}")
    abi = '0.11' if control_bytes == 16384 else '0.7/0.8'
    print(f"  wake root port, capture fresh ABI {abi} allocation state, verify reset-state DMA before BME")
    print("  verify singleton viable IOMMU group, bind only this endpoint to vfio-pci")
    print("  enable MSE with BME off; run bounded per-page allocation and payload checks")
    print("  optional --page-isolation-pages N writes N distinct pages, then rereads all pages in one helper session")
    print("  optional --sustained-iterations N performs repeated full-page write/read checks on one page")
    print("  optional --unowned-read-probe requires ownership error/zero data, then verifies owned-page recovery")
    print("  each helper must return 0 and emit ROUNDTRIP_CLEANUP_COMPLETE before next ID")
    print("  live mode requires a unique --log-dir; logs and before/after evidence are exclusive-create")
    print("  only then restore original unbound state and root power policy")
    print("  any nonzero, signal, timeout, or uncertain state retains VFIO and root awake")
    print("  ABI 0.7/0.8 has no session-generation/free/selector-disable command; allocations persist")
    if control_bytes == 16384:
        print('  selected combined ABI0.11:16-KiB control, native128 discovered profile, packet TX/session stopped')
        print('  helper must match BAR0_BYTES=16384 and DMA_BEAT_BYTES=16; no packet commands are issued')


def read_u(path: Path, offset: int, size: int) -> int:
    with path.open("rb", buffering=0) as f:
        f.seek(offset)
        raw = f.read(size)
    if len(raw) != size:
        raise RuntimeError(f"short config read at {path}:{offset:#x}")
    return int.from_bytes(raw, "little")


def write_u(path: Path, offset: int, size: int, value: int):
    with path.open("r+b", buffering=0) as f:
        f.seek(offset)
        if f.write(value.to_bytes(size, "little")) != size:
            raise RuntimeError(f"short config write at {path}:{offset:#x}")
        f.seek(offset)
        if f.read(size) != value.to_bytes(size, "little"):
            raise RuntimeError(f"config readback mismatch at {path}:{offset:#x}")


def identity(dev: Path):
    if ((dev / "vendor").read_text().strip() != f"0x{VENDOR:04x}" or
            (dev / "device").read_text().strip() != f"0x{DEVICE:04x}" or
            (dev / "class").read_text().strip() != "0xff0000"):
        raise RuntimeError(f"unexpected endpoint identity/class at {dev.name}")


def bar_layout(control_bytes=4096):
    if control_bytes not in (4096, 16384):
        raise RuntimeError('unsupported control aperture')
    return ((0, 0x10, control_bytes), BAR_LAYOUT[1])


def bars(dev: Path, control_bytes=4096):
    resource_layout = bar_resources(dev, control_bytes)
    values = []
    for (index, offset, _size), (start, _end, _flags) in zip(bar_layout(control_bytes), resource_layout):
        raw = read_u(dev / "config", offset, 4)
        if raw & 0xF or raw & ~0xF != start:
            raise RuntimeError(f"BAR{index} config/resource mismatch")
        values.append(raw)
    return tuple(values)


def bar_resources(dev: Path, control_bytes=4096):
    rows = (dev / "resource").read_text().splitlines()
    result = []
    for index, _offset, size in bar_layout(control_bytes):
        start, end, flags = (int(v, 16) for v in rows[index].split())
        if not start or end - start + 1 != size or not flags & 0x200 or flags & 0x2000:
            raise RuntimeError(f"BAR{index} assignment/type/size mismatch")
        result.append((start, end, flags))
    return tuple(result)


def check_snapshot(snapshot, expected_previous, control_bytes=4096):
    bar_layout(control_bytes)
    combined = control_bytes == 16384
    if snapshot.get("abi") not in (([0, 11],) if combined else ([0, 7], [0, 8])):
        expected_abi = '0.11' if combined else '0.7 or0.8'
        raise RuntimeError(f"fresh capture must be ABI {expected_abi}, got {snapshot.get('abi')}")
    if combined:
        expected = dict(interface=[0, 2], native_beat_bytes=16, max_chunk_bytes=2032,
                        control_native=0x800, host_aperture_bytes=0x100000)
        if snapshot.get('dma_transport_profile') != expected:
            raise RuntimeError('combined DMA profile missing or mismatched')
        packet = snapshot.get('packet_quiescence', {})
        if (packet.get('magic') != 0x31544b50 or packet.get('revision') != 1 or
                type(packet.get('policy')) is not int or packet['policy'] & 255 or
                type(packet.get('active_pending_session')) is not int or
                packet['active_pending_session'] != 0):
            raise RuntimeError('combined packet TX/test session must already be stopped')
    if not (snapshot.get("control_ready") and snapshot.get("application_ready") and
            snapshot.get("memory_enabled") and not snapshot.get("platform_failed")):
        raise RuntimeError("platform is not ready with memory enabled")
    ddr_caps = [c for c in snapshot.get("capabilities", [])
                if c.get("type") == 2 and c.get("instance") == 0]
    if len(ddr_caps) != 1 or not ddr_caps[0].get("present") or not ddr_caps[0].get("ready"):
        raise RuntimeError("DDR capability is absent or not ready")
    window = snapshot.get("ddr_dma_window", {})
    if not window.get("service_present") or window.get("busy") or window.get("config_error"):
        raise RuntimeError("real DDR DMA service is absent, busy, or in config error")
    allocation = snapshot.get("allocation", {})
    if not allocation.get("service_present") or allocation.get("request_pending") or \
            allocation.get("request_inflight") or allocation.get("result_valid"):
        raise RuntimeError("allocation service unavailable or has unacknowledged/in-flight result")
    if allocation.get("result_id") != expected_previous:
        raise RuntimeError("fresh same-session acknowledged result ID differs from --previous-result-id")
    dma_error = snapshot.get("ddr_dma_error", {})
    if dma_error.get("valid"):
        raise RuntimeError("platform records a DDR DMA operation error")


def helper_profile(helper: Path):
    """The helper's compiled DMA profile (no hardware access)."""
    try:
        out = subprocess.run([str(helper), "--profile"], text=True, capture_output=True,
                             timeout=10).stdout
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise RuntimeError(f"cannot query helper profile: {exc}") from exc
    match = re.fullmatch(r"DMA_BEAT_BYTES=(\d+) BAR0_BYTES=(\d+)\s*", out)
    if not match:
        raise RuntimeError("helper does not report --profile; rebuild it "
                           "(make platform-ddr-roundtrip-tool / -tool128 / platform-ddr-combined-tool128)")
    return int(match.group(1)), int(match.group(2))


def check_helper_profile(snapshot, profile, control_bytes=4096):
    """Refuse before binding when the helper was built for another DMA width/aperture."""
    beat, bar0 = profile
    advertised = (snapshot.get("dma_transport_profile") or {}).get("native_beat_bytes", 8)
    if bar0 != control_bytes:
        raise RuntimeError(f"helper built for BAR0_BYTES={bar0}, workflow uses {control_bytes}")
    if beat != advertised:
        target = {8: "platform-ddr-roundtrip-tool (build/pcie-ddr-roundtrip)",
                  16: ("platform-ddr-combined-tool128 (build/pcie-ddr-combined128)" if control_bytes == 16384
                       else "platform-ddr-roundtrip-tool128 (build/pcie-ddr-roundtrip128)")}.get(advertised, "?")
        raise RuntimeError(f"image advertises {advertised}-byte DMA beats but the helper is built for "
                           f"{beat}; use make {target}")


def fresh_snapshot(dev: Path):
    scripts = Path(__file__).resolve().parent
    def load(name, filename):
        spec = importlib.util.spec_from_file_location(name, scripts / filename)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        return module
    reader = load("read_platform_pcie_workflow", "read-platform-pcie.py")
    decoder = load("read_platform_control_workflow", "read-platform-control.py")
    raw = reader.capture(dev, temporary_memory_decode=True)
    result = decoder.decode(raw)
    if result['abi'] == [0, 11]:
        result['packet_quiescence'] = {
            name: int.from_bytes(raw[offset:offset+4], 'little')
            for name, offset in (('magic', 0x1000), ('revision', 0x1004),
                                 ('policy', 0x1014), ('active_pending_session', 0x1044))}
    return result


def group_members(sysfs: Path, dev: Path):
    link = dev / "iommu_group"
    if not link.exists():
        raise RuntimeError("endpoint has no IOMMU group")
    group = link.resolve().name
    members_dir = sysfs / "kernel/iommu_groups" / group / "devices"
    members = sorted(p.name for p in members_dir.iterdir())
    if members != [BDF]:
        raise RuntimeError(f"IOMMU group {group} is not isolated to {BDF}: {members}")
    return group


def root_children(root: Path):
    return sorted(p.name for p in root.iterdir() if re.fullmatch(r"[0-9a-f]{4}:[0-9a-f]{2}:[0-9a-f]{2}\.[0-7]", p.name))


def verify_endpoint(dev: Path, saved_bars, expected_commands, control_bytes=4096):
    identity(dev)
    if read_u(dev / "config", 0, 4) != 0x00011172:
        raise RuntimeError("PCI identity is unresponsive or unexpected")
    if bars(dev, control_bytes) != saved_bars:
        raise RuntimeError("BAR assignment changed")
    command = read_u(dev / "config", 4, 2)
    if command == 0xFFFF or command not in expected_commands or command & BUS_MASTER:
        allowed = ", ".join(f"{value:#06x}" for value in expected_commands)
        raise RuntimeError(f"PCI command mismatch: observed {command:#06x}, allowed {allowed}")
    return command


def restore_vfio_config(dev: Path, saved_bars, saved_resources, target_command, control_bytes=4096):
    """After VFIO fd close, restore BAR words without trusting stale config."""
    identity(dev)
    if bar_resources(dev, control_bytes) != saved_resources:
        raise RuntimeError("Linux BAR resource assignments/topology changed")
    config_identity = read_u(dev / "config", 0, 4)
    command = read_u(dev / "config", 4, 2)
    if config_identity != 0x00011172 or command == 0xFFFF or command & BUS_MASTER:
        raise RuntimeError("unresponsive identity or BME set during post-helper config repair")
    write_u(dev / "config", 4, 2, target_command & ~MEMORY)
    for (_index, offset, _size), value in zip(bar_layout(control_bytes), saved_bars):
        observed = read_u(dev / "config", offset, 4)
        if observed != value:
            write_u(dev / "config", offset, 4, value)
    write_u(dev / "config", 4, 2, target_command)
    if read_u(dev / "config", 4, 2) != target_command:
        raise RuntimeError("PCI command did not restore after BAR verification")
    if bars(dev, control_bytes) != saved_bars:
        raise RuntimeError("BAR config did not restore from saved Linux resources")


def _signal(signum, _frame):
    global cancel_signal
    cancel_signal = signum
    if active_child is not None and active_child.poll() is None:
        try:
            os.kill(active_child.pid, signum)
        except ProcessLookupError:
            pass


def _write_text(path: Path, value: str):
    path.write_text(value)
    if path.read_text().strip() != value.strip():
        raise RuntimeError(f"readback mismatch for {path}")


def _write_command(path: Path, value: str):
    """Write sysfs command nodes, which are intentionally write-only."""
    with path.open("w") as stream:
        stream.write(value + "\n")


def driver_owned(dev: Path):
    link = dev / "driver"
    return link.exists() or link.is_symlink()


def write_override(path: Path, value: str):
    path.write_text(value + "\n")
    observed = path.read_text().strip()
    if observed == "(null)":
        observed = ""
    expected = "" if value == "(null)" else value
    if observed != expected:
        raise RuntimeError("driver_override readback mismatch")


def normalized_override(value: str):
    value = value.strip()
    return "" if value == "(null)" else value


def sha256(path: Path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def write_json_exclusive(path: Path, value):
    with path.open("x", encoding="utf-8") as stream:
        json.dump(value, stream, indent=2, sort_keys=True)
        stream.write("\n")
        stream.flush()
        os.fsync(stream.fileno())


def output_paths(args):
    isolation_pages = getattr(args, "page_isolation_pages", 0)
    sustained_iterations = getattr(args, "sustained_iterations", 0)
    if isolation_pages:
        first = args.previous_result_id + 1
        last = args.previous_result_id + isolation_pages
        logs = [args.log_dir / f"pcie-ddr-isolation-{first}-{last}.log"]
    elif sustained_iterations:
        request_id = args.previous_result_id + 1
        logs = [args.log_dir / f"pcie-ddr-sustained-{request_id}.log"]
    elif getattr(args, "unowned_read_probe", False):
        request_id = args.previous_result_id + 1
        logs = [args.log_dir / f"pcie-ddr-unowned-read-{request_id}.log"]
    else:
        logs = [args.log_dir / f"pcie-ddr-{args.previous_result_id + n + 1}.log"
                for n in range(args.repeat)]
    return [args.log_dir / "workflow-before.json",
            args.log_dir / "workflow-after.json",
            *logs]


def isolation_proof_present(text, expected_pages):
    marker = re.compile(
        r"^MULTIPAGE_ISOLATION_PASS pages=(\d+) ids=([0-9]+(?:,[0-9]+)*) "
        r"unique_contents_reread=verified$")
    for line in text.splitlines():
        match = marker.fullmatch(line)
        if not match or int(match.group(1)) != expected_pages:
            continue
        page_ids = [int(value) for value in match.group(2).split(",")]
        if (len(page_ids) == expected_pages and len(set(page_ids)) == expected_pages and
                all(0 <= page_id < (1 << 20) for page_id in page_ids)):
            return True
    return False


def sustained_proof_present(text, expected_iterations):
    marker = re.compile(
        r"^SUSTAINED_INTEGRITY_PASS iterations=(\d+) page=(\d+) "
        r"final_contents_reread=verified$")
    for line in text.splitlines():
        match = marker.fullmatch(line)
        if (match and int(match.group(1)) == expected_iterations and
                0 <= int(match.group(2)) < (1 << 20)):
            return True
    return False


def unowned_read_proof_present(text):
    marker = re.compile(
        r"^UNOWNED_READ_REJECT_RECOVERY_PASS allocated_page=(\d+) "
        r"rejected_page=(\d+) error=4 zero_data=verified recovery_read=verified$")
    for line in text.splitlines():
        match = marker.fullmatch(line)
        if match and int(match.group(2)) > int(match.group(1)):
            return True
    return False


def reserve_outputs(args):
    paths = output_paths(args)
    collisions = [path for path in paths if path.exists() or path.is_symlink()]
    if collisions:
        raise RuntimeError("evidence/log path already exists; choose a fresh log directory: " +
                           ", ".join(str(path) for path in collisions))
    handles = []
    try:
        for path in paths[2:]:
            handles.append(path.open("xb"))
    except Exception:
        for handle in handles:
            handle.close()
        raise
    return paths[0], paths[1], handles


def live(args, sysfs: Path, runner=subprocess.run):
    global active_child, cancel_signal
    control_bytes = getattr(args, 'control_bytes', 4096)
    bar_layout(control_bytes)
    dev = sysfs / "bus/pci/devices" / BDF
    root = sysfs / "bus/pci/devices" / ROOT_BDF
    if not dev.is_dir() or not root.is_dir():
        raise RuntimeError("reviewed endpoint/root port not present")
    before_path, after_path, log_handles = reserve_outputs(args)
    power = root / "power/control"
    try:
        old_power = power.read_text().strip()
    except Exception:
        for handle in log_handles:
            handle.close()
        raise
    if old_power not in ("auto", "on"):
        for handle in log_handles:
            handle.close()
        raise RuntimeError(f"unexpected root runtime-PM policy: {old_power}")

    # Setup before VFIO ownership is reversible; once bind is attempted, any
    # failure intentionally retains the awake root and current endpoint state.
    try:
        _write_text(power, "on")
        if power.read_text().strip() != "on":
            raise RuntimeError("root port did not remain awake")
    except Exception:
        _write_text(power, old_power)
        for handle in log_handles:
            handle.close()
        raise
    unsafe = False
    bound = False
    try:
        if root_children(root.resolve()) != [BDF]:
            raise RuntimeError(f"{ROOT_BDF} must have exactly one child, {BDF}")
        if (root / "vendor").read_text().strip() != "0x8086" or \
                (root / "device").read_text().strip() != "0x3c08":
            raise RuntimeError(f"unexpected upstream root-port identity at {ROOT_BDF}")
        if not dev.exists() or dev.resolve().parent != root.resolve():
            raise RuntimeError(f"{BDF} is not a direct child of {ROOT_BDF}")
        identity(dev)
        if driver_owned(dev):
            raise RuntimeError("endpoint must begin unbound")
        saved_resources = bar_resources(dev, control_bytes)
        saved_bars = bars(dev, control_bytes)
        original_command = read_u(dev / "config", 4, 2)
        if original_command & BUS_MASTER:
            raise RuntimeError("original command has BME enabled")
        if original_command & MEMORY:
            raise RuntimeError("pre-bind verified DMA reset requires original MSE off")
        override_path = dev / "driver_override"
        old_override = normalized_override(override_path.read_text())
        group = group_members(sysfs, dev)
        snapshot = fresh_snapshot(dev)
        check_snapshot(snapshot, args.previous_result_id, control_bytes)
        check_helper_profile(snapshot, helper_profile(args.helper), control_bytes)
        source_dir = Path(__file__).resolve().parent
        before = {
            "captured_utc": datetime.now(timezone.utc).isoformat(),
            "endpoint": BDF,
            "root_port": ROOT_BDF,
            "root_power_control_before": old_power,
            "driver_override_before": old_override,
            "pci_command_before": f"0x{original_command:04x}",
            "bar_config_words_before": [f"0x{x:08x}" for x in saved_bars],
            "bar_resources_before": [
                {"start": f"0x{start:x}", "end": f"0x{end:x}", "flags": f"0x{flags:x}"}
                for start, end, flags in saved_resources],
            "iommu_group": group,
            "allocation_previous_result_id": args.previous_result_id,
            "repeat": args.repeat,
            "control_bytes": control_bytes,
            "page_isolation_pages": getattr(args, "page_isolation_pages", 0),
            "sustained_iterations": getattr(args, "sustained_iterations", 0),
            "unowned_read_probe": getattr(args, "unowned_read_probe", False),
            "length": args.length,
            "pattern": args.pattern,
            "seed": args.seed,
            "snapshot": snapshot,
            "sha256": {
                "helper": sha256(args.helper),
                "helper_source": sha256(source_dir / "pcie-ddr-roundtrip.c"),
                "workflow_source": sha256(Path(__file__).resolve()),
            },
        }
        write_json_exclusive(before_path, before)
    except Exception:
        for handle in log_handles:
            handle.close()
        _write_text(power, old_power)
        raise
    try:
        if cancel_signal:
            raise RuntimeError("cancellation received before VFIO bind")
        runner(["modprobe", "vfio-pci"], check=True)
        unsafe = True
        write_override(override_path, "vfio-pci")
        _write_command(sysfs / "bus/pci/drivers/vfio-pci/bind", BDF)
        bound = True
        if not driver_owned(dev) or dev.joinpath("driver").resolve().name != "vfio-pci":
            raise RuntimeError("endpoint did not bind to vfio-pci")
        # vfio-pci may set PCI_COMMAND_MEMORY while taking ownership. Allow
        # only that exact kernel-added bit; BME and every other bit remain forbidden.
        verify_endpoint(dev, saved_bars,
                        (original_command, original_command | MEMORY), control_bytes)
        # Set MSE only. BME remains clear until the helper's validated gate.
        write_u(dev / "config", 4, 2, original_command | MEMORY)
        if read_u(dev / "config", 4, 2) != original_command | MEMORY:
            raise RuntimeError("MSE-only command readback mismatch")

        isolation_pages = getattr(args, "page_isolation_pages", 0)
        sustained_iterations = getattr(args, "sustained_iterations", 0)
        helper_runs = 1 if isolation_pages or sustained_iterations else args.repeat
        for n in range(helper_runs):
            if cancel_signal:
                raise RuntimeError("cancellation received between helper runs")
            request_id = args.previous_result_id + n + 1
            if isolation_pages:
                log = args.log_dir / f"pcie-ddr-isolation-{request_id}-{request_id + isolation_pages - 1}.log"
            elif sustained_iterations:
                log = args.log_dir / f"pcie-ddr-sustained-{request_id}.log"
            elif getattr(args, "unowned_read_probe", False):
                log = args.log_dir / f"pcie-ddr-unowned-read-{request_id}.log"
            else:
                log = args.log_dir / f"pcie-ddr-{request_id}.log"
            cmd = [str(args.helper), BDF, group, "--allow-ddr-roundtrip",
                   hex(request_id), hex(request_id - 1), str(args.length),
                   args.pattern, hex(args.seed)]
            if isolation_pages:
                cmd.append(str(isolation_pages))
            elif sustained_iterations:
                cmd.extend(("1", str(sustained_iterations)))
            elif getattr(args, "unowned_read_probe", False):
                cmd.extend(("1", "0", "unowned-read-probe"))
            output = log_handles[n]
            active_child = subprocess.Popen(cmd, stdout=output, stderr=subprocess.STDOUT,
                                            start_new_session=True)
            child = active_child
            if cancel_signal:
                try:
                    os.kill(child.pid, cancel_signal)
                except ProcessLookupError:
                    pass
            rc = active_child.wait()
            output.flush()
            active_child = None
            text = log.read_text(errors="replace")
            print(f"request {request_id}: helper exit {rc}; log {log}")
            isolation_marker = (not isolation_pages or
                                isolation_proof_present(text, isolation_pages))
            sustained_marker = (not sustained_iterations or
                                sustained_proof_present(text, sustained_iterations))
            unowned_marker = (not getattr(args, "unowned_read_probe", False) or
                              (unowned_read_proof_present(text) and
                               "UNOWNED_READ_REJECT_RECOVERY_COMPLETE" in text))
            if (rc != 0 or "ROUNDTRIP_CLEANUP_COMPLETE" not in text or
                    not isolation_marker or not sustained_marker or not unowned_marker):
                raise RuntimeError(f"request {request_id} did not prove successful cleanup; VFIO/root state retained")
            if not driver_owned(dev) or dev.joinpath("driver").resolve().name != "vfio-pci":
                raise RuntimeError("endpoint lost VFIO ownership after helper exit")
            restore_vfio_config(dev, saved_bars, saved_resources,
                                original_command | MEMORY, control_bytes)
            if cancel_signal:
                raise RuntimeError("cancellation was received; VFIO/root state retained")

        # Final normal-success restoration. Every step is read back; a failure
        # leaves root awake and avoids further automatic teardown.
        if cancel_signal:
            raise RuntimeError("cancellation received; retaining VFIO/root state")
        if not driver_owned(dev) or dev.joinpath("driver").resolve().name != "vfio-pci":
            raise RuntimeError("VFIO ownership changed before normal restoration")
        verify_endpoint(dev, saved_bars, (original_command | MEMORY,), control_bytes)
        restore_vfio_config(dev, saved_bars, saved_resources, original_command, control_bytes)
        _write_command(sysfs / "bus/pci/drivers/vfio-pci/unbind", BDF)
        bound = False
        if driver_owned(dev):
            raise RuntimeError("endpoint remained bound after VFIO unbind")
        restore_vfio_config(dev, saved_bars, saved_resources, original_command, control_bytes)
        if bars(dev, control_bytes) != saved_bars or read_u(dev / "config", 4, 2) != original_command:
            raise RuntimeError("original BAR/command state did not restore exactly")
        write_override(override_path, old_override)
        restored_override = override_path.read_text().strip()
        restored_override = normalized_override(restored_override)
        if restored_override != old_override:
            raise RuntimeError("driver_override did not restore")
        final_snapshot = fresh_snapshot(dev)
        allocation_advance = (1 if (getattr(args, "sustained_iterations", 0) or
                                    getattr(args, "unowned_read_probe", False)) else
                              (getattr(args, "page_isolation_pages", 0) or args.repeat))
        last_request_id = args.previous_result_id + allocation_advance
        check_snapshot(final_snapshot, last_request_id, control_bytes)
        after = {
            "captured_utc": datetime.now(timezone.utc).isoformat(),
            "endpoint": BDF,
            "root_port": ROOT_BDF,
            "root_power_control_before": old_power,
            "root_power_control_at_snapshot": power.read_text().strip(),
            "root_power_control_to_restore": old_power,
            "pci_command_after": f"0x{read_u(dev / 'config', 4, 2):04x}",
            "bar_config_words_after": [f"0x{x:08x}" for x in bars(dev, control_bytes)],
            "driver_after": None,
            "allocation_expected_result_id": last_request_id,
            "snapshot": final_snapshot,
            "sha256": before["sha256"],
        }
        write_json_exclusive(after_path, after)
        _write_text(power, old_power)
        print("workflow cleanup complete: original unbound state and root power policy restored")
        for handle in log_handles:
            handle.close()
        return 0
    except Exception:
        if active_child is not None:
            print("Waiting for the supervised helper to exit; its mappings remain owned.", file=sys.stderr)
            active_child.wait()
        if unsafe:
            print("RECOVERY REQUIRED: endpoint/root left in current state; retain vfio-pci ownership and root power=on.", file=sys.stderr)
            print("Do not unbind or restore runtime PM while a child may be live or DMA state is uncertain.", file=sys.stderr)
        elif not bound:
            _write_text(power, old_power)
        for handle in log_handles:
            handle.close()
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--plan", action="store_true")
    mode.add_argument("--allow-ddr-roundtrip", action="store_true")
    parser.add_argument("--helper", type=Path)
    parser.add_argument('--control-bytes', type=int, choices=(4096, 16384), default=4096)
    parser.add_argument("--sysfs-root", type=Path, default=Path("/sys"), help=argparse.SUPPRESS)
    parser.add_argument("--previous-result-id", type=lambda x: int(x, 0))
    parser.add_argument("--repeat", type=int, default=1)
    parser.add_argument("--page-isolation-pages", type=int, default=0,
                        help=f"allocate/write/reread 2..{MAX_ISOLATION_PAGES} distinct pages in one helper session")
    parser.add_argument("--sustained-iterations", type=int, default=0,
                        help=f"run 1..{MAX_SUSTAINED_ITERATIONS} full-page write/read iterations on one page")
    parser.add_argument("--unowned-read-probe", action="store_true",
                        help="read one unallocated healthy page, require error/zero data, then verify owned-page recovery")
    parser.add_argument("--length", type=lambda x: int(x, 0), default=64)
    parser.add_argument("--pattern", choices=("ramp", "checker", "xorshift32"), default="ramp")
    parser.add_argument("--seed", type=lambda x: int(x, 0), default=0)
    parser.add_argument("--log-dir", type=Path,
                        help="unique evidence directory for this trial; existing output names are refused")
    args = parser.parse_args()
    if not args.allow_ddr_roundtrip:
        plan(args.control_bytes)
        return 0
    if args.helper is None or args.previous_result_id is None:
        parser.error("live mode requires --helper and --previous-result-id")
    if args.log_dir is None:
        parser.error("live mode requires a unique --log-dir")
    if not 1 <= args.repeat <= MAX_REPEAT:
        parser.error(f"--repeat must be 1..{MAX_REPEAT}; each run permanently consumes one allocator page")
    if args.page_isolation_pages != 0 and not 2 <= args.page_isolation_pages <= MAX_ISOLATION_PAGES:
        parser.error(f"--page-isolation-pages must be 0 (disabled) or 2..{MAX_ISOLATION_PAGES}")
    if args.page_isolation_pages and args.repeat != 1:
        parser.error("--page-isolation-pages and --repeat > 1 are separate test modes")
    if args.sustained_iterations and not 1 <= args.sustained_iterations <= MAX_SUSTAINED_ITERATIONS:
        parser.error(f"--sustained-iterations must be 1..{MAX_SUSTAINED_ITERATIONS}")
    if args.sustained_iterations and (args.page_isolation_pages or args.repeat != 1):
        parser.error("--sustained-iterations is a one-page mode, separate from isolation and --repeat > 1")
    if args.unowned_read_probe and (args.page_isolation_pages or args.sustained_iterations or
                                    args.repeat != 1 or args.length != 8):
        parser.error("--unowned-read-probe requires one allocation, no other mode, and --length 8")
    allocation_advance = (1 if (args.sustained_iterations or args.unowned_read_probe) else
                          (args.page_isolation_pages or args.repeat))
    if args.previous_result_id < 0 or args.previous_result_id + allocation_advance > 0xFFFFFFFF:
        parser.error("allocation IDs must not wrap")
    if args.length < 8 or args.length > 4096 or args.length % 8:
        parser.error("--length must be an 8-byte multiple from 8 through 4096")
    if args.control_bytes == 16384 and (args.length % 16 or args.unowned_read_probe):
        parser.error('combined native128 workflow requires16-byte aligned length; unowned8-byte probe is separate')
    if not 0 <= args.seed <= 0xFFFFFFFF:
        parser.error("--seed must fit in 32 bits")
    args.helper = args.helper.resolve()
    if not args.helper.is_file():
        parser.error("helper binary does not exist")
    args.log_dir.mkdir(parents=True, exist_ok=True)
    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGQUIT, signal.SIGPIPE):
        signal.signal(sig, _signal)
    try:
        return live(args, args.sysfs_root.resolve())
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as exc:
        print(f"REFUSED/FAILED: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
