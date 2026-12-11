#!/usr/bin/env python3
"""Explicit consuming reset-held QSFP snapshot; default plan has no device access."""
import argparse
import ctypes
import fcntl
import importlib.util
import json
import mmap
import os
from pathlib import Path
import signal

BDF = '0000:02:00.0'
ROOT_BDF = '0000:00:03.0'
REPO = Path(__file__).resolve().parents[1]


def module(name, filename):
    spec = importlib.util.spec_from_file_location(name, REPO / 'scripts' / filename)
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


reader = module('qsfp_pcie_reader', 'read-platform-pcie.py')
control = module('qsfp_control', 'read-platform-control.py')


class OrderedMMIO:
    """Native aligned 32-bit volatile loads/stores, with full compiler/CPU fences."""
    def __init__(self, library, mapping):
        self.library = ctypes.CDLL(str(library))
        self.library.catapult_qsfp_read32.argtypes = [ctypes.c_void_p, ctypes.c_uint32,
                                                    ctypes.POINTER(ctypes.c_uint32)]
        self.library.catapult_qsfp_read32.restype = ctypes.c_int
        self.library.catapult_qsfp_snap.argtypes = [ctypes.c_void_p, ctypes.c_uint32,
                                                  ctypes.c_uint32]
        self.library.catapult_qsfp_snap.restype = ctypes.c_int
        self.mapping = mapping
        self.address = ctypes.addressof(ctypes.c_char.from_buffer(mapping))

    def read(self, offset):
        if type(offset) is not int or not 0 <= offset < 4096 or offset % 4:
            raise ValueError('unaligned or out-of-range MMIO read')
        value = ctypes.c_uint32()
        if self.library.catapult_qsfp_read32(self.address, offset, ctypes.byref(value)):
            raise ValueError('native MMIO read rejected')
        return value.value

    def write(self, offset, value):
        if (offset not in (0x500, 0x540) or type(offset) is not int or
                type(value) is not int or value != 0x534e4150):
            raise ValueError('only a full-width SNAP command is permitted')
        if self.library.catapult_qsfp_snap(self.address, offset, value):
            raise ValueError('native SNAP write rejected')


def capture(dev, library, port):
    """Caller holds root awake and excludes reset/other host tools.

    The advisory lock excludes this tool's instances; it does not prevent an
    unrelated root process or kernel driver bind. The reviewed trial supplies
    that exclusive administrative ownership. No bus mastering is enabled.
    """
    if type(port) is not int or port not in (0, 1):
        raise ValueError('logical port must be 0 or 1')
    if dev.name != BDF or dev.resolve().parent.name != ROOT_BDF:
        raise ValueError('not the reviewed FPGA/root pair')
    if (dev.resolve().parent / 'power/control').read_text().strip() != 'on':
        raise ValueError('supervisor must keep the reviewed root port awake')
    with (dev / 'config').open('r+b', buffering=0) as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        reader.validate_device(dev, allow_memory_decode_disabled=True)
        _, original = reader.config_command(dev)
        fd = os.open(dev / 'resource0', os.O_RDWR | os.O_SYNC | os.O_CLOEXEC)
        changed = False
        try:
            if not original & 2:
                changed = True
                reader.set_command(dev, original | 2)
            with mmap.mmap(fd, 4096, flags=mmap.MAP_SHARED,
                           prot=mmap.PROT_READ | mmap.PROT_WRITE) as mapping:
                transport = OrderedMMIO(library, mapping)
                before = control.decode(bytes(mapping))
                def command(offset, value):
                    # Recheck binding, config and aperture immediately before
                    # the only store, not just at mmap admission.
                    reader.validate_device(dev)
                    if reader.config_command(dev)[1] != original | 2:
                        raise ValueError('PCI command changed before SNAP')
                    transport.write(offset, value)
                try:
                    result = control.capture_qsfp(transport.read, command, port)
                except (ValueError, RuntimeError, TimeoutError) as exc:
                    result = {'logical_port': port, 'capture_succeeded': False,
                              'error': str(exc), 'error_type': type(exc).__name__}
                else:
                    result['capture_succeeded'] = True
                result['before'] = before
                result['after'] = control.decode(bytes(mapping))
                return result
        finally:
            os.close(fd)
            if changed:
                reader.set_command(dev, original)
            if reader.config_command(dev)[1] != original:
                raise OSError('PCI command did not restore exactly')


def interrupted(signum, _frame):
    raise InterruptedError(f'interrupted by signal {signum}; inspect stored status before any capture')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--allow-consuming-qsfp-snapshot', action='store_true')
    parser.add_argument('--logical-port', type=int, choices=(0, 1))
    parser.add_argument('--library', type=Path, default=REPO / 'build/qsfp-mmio32.so')
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    if not args.allow_consuming_qsfp_snapshot:
        print('Plan only; no device access. Explicit SNAP consumes candidate PCS diagnostics; '
              'PHY resets stay held. Require an awake isolated root, unbound BME-off '
              'ABI 0.8 endpoint, exclusive administrative ownership and exact-image review.')
        return 0
    if args.logical_port is None or args.output is None:
        parser.error('explicit logical port and a new output file are required')
    for signum in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(signum, interrupted)
    try:
        # Exclusive creation refuses accidental overwrite of prior evidence.
        with args.output.open('x') as log:
            try:
                result = capture(Path('/sys/bus/pci/devices') / BDF,
                                 args.library.resolve(strict=True), args.logical_port)
            except BaseException as exc:
                log.write(json.dumps({'transport_failed': True, 'error': str(exc)}, indent=2) + '\n')
                raise
            log.write(json.dumps(result, indent=2) + '\n')
        print(json.dumps(result, indent=2))
        return 0 if result['capture_succeeded'] else 1
    except (OSError, ValueError, RuntimeError) as exc:
        parser.exit(1, f'ERROR: {exc}\n')


if __name__ == '__main__':
    raise SystemExit(main())
