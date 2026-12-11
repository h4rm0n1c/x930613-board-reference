#!/usr/bin/env python3
"""Native MMIO width/limits and consuming-capture lifetime on fake sysfs only."""
import contextlib
import ctypes
import importlib.util
import io
import mmap
from pathlib import Path
import struct
import subprocess
import tempfile
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('qsfp_transport', REPO / 'scripts/capture-platform-qsfp.py')
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)


class TransportTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory(prefix='qsfp-native-')
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.library = Path(cls.tmp.name) / 'qsfp.so'
        subprocess.run(['cc', '-std=c11', '-Wall', '-Wextra', '-Werror', '-O2',
                        '-shared', '-fPIC', '-o', str(cls.library),
                        str(REPO / 'scripts/qsfp-mmio32.c')], check=True)

    def setUp(self):
        self.tmpdir = tempfile.TemporaryDirectory(prefix='qsfp-sysfs-')
        self.addCleanup(self.tmpdir.cleanup)
        self.root = Path(self.tmpdir.name) / tool.ROOT_BDF
        self.dev = self.root / tool.BDF
        self.dev.mkdir(parents=True)
        (self.root / 'power').mkdir()
        (self.root / 'power/control').write_text('on')
        (self.root / 'resource').write_text('1000 1fff 200\n')
        for key, value in {'vendor': '0x1172', 'device': '0x0001', 'class': '0xff0000',
                           'resource': '1000 1fff 200\n'}.items():
            (self.dev / key).write_text(value)
        self.config = bytearray(20)
        struct.pack_into('<I', self.config, 0, 0x00011172)
        struct.pack_into('<I', self.config, 16, 0x1000)
        (self.dev / 'config').write_bytes(self.config)
        self.bar = bytearray(4096)
        for offset, value in {0: 0x50544143, 4: 8, 8: 64, 12: 4096,
                              16: 0x100, 20: 5, 24: 16, 28: 0x300,
                              0x24: 0x400, 0x28: 16, 0x300: 0x703}.items():
            struct.pack_into('<I', self.bar, offset, value)
        for slot, kind in enumerate((1, 2, 3, 4, 9)):
            window = {3: 0x00400500, 4: 0x00400540, 9: 0x00100400}.get(kind, 0)
            # Legacy PCIe discovery is interface0.1; only DDR/QSFP/events
            # use0.2 in this fixture. PCIe0.2 now declares a DMA profile.
            interface = 1 if kind == 1 else 2
            struct.pack_into('<IIII', self.bar, 0x100 + slot * 16, kind, interface, 1, window)
        for base in (0x500, 0x540):
            struct.pack_into('<I', self.bar, base + 4, 15)
        (self.dev / 'resource0').write_bytes(self.bar)

    def test_native_load_store_width_and_rejections(self):
        with mmap.mmap(-1, 4096) as mapping:
            transport = tool.OrderedMMIO(self.library, mapping)
            mapping[:] = bytes([0xa5]) * 4096
            for offset in (0x500, 0x540):
                transport.write(offset, 0x534e4150)
                self.assertEqual(transport.read(offset), 0x534e4150)
                self.assertEqual(mapping[offset-1], 0xa5)
                self.assertEqual(mapping[offset+4], 0xa5)
            before = mapping[:]
            for offset, value in ((0, 0x534e4150), (0x501, 0x534e4150), (0x500, 1)):
                with self.assertRaises(ValueError): transport.write(offset, value)
                self.assertEqual(transport.library.catapult_qsfp_snap(transport.address, offset, value), -1)
            for offset in (-4, 1, 4096):
                with self.assertRaises(ValueError): transport.read(offset)
                value = ctypes.c_uint32()
                self.assertEqual(transport.library.catapult_qsfp_read32(
                    transport.address, offset, ctypes.byref(value)), -1)
            self.assertEqual(mapping[:], before)

    def capture_with_response(self, port, status):
        original_write = tool.OrderedMMIO.write
        def respond(transport, offset, value):
            original_write(transport, offset, value)
            struct.pack_into('<II', transport.mapping, offset + 4, status, 1)
            for n in range(5):
                struct.pack_into('<I', transport.mapping, offset + 16 + n*4,
                                 n + 19 if status == 47 else 0)
        with mock.patch.object(tool.OrderedMMIO, 'write', respond):
            return tool.capture(self.dev, self.library, port)

    def test_both_ports_success_restores_exact_command(self):
        for port in (0, 1):
            for original in (0, 2):
                (self.dev / 'resource0').write_bytes(self.bar)
                struct.pack_into('<H', self.config, 4, original)
                (self.dev / 'config').write_bytes(self.config)
                result = self.capture_with_response(port, 47)
                self.assertTrue(result['capture_succeeded'])
                self.assertEqual(result['raw_words'], [19, 20, 21, 22, 23])
                self.assertEqual(result['capture_sequence'], 1)
                self.assertTrue(result['after']['qsfp_diagnostics'][port]['valid'])
                self.assertEqual((self.dev / 'config').read_bytes(), self.config)
                self.assertEqual(struct.unpack_from('<I', (self.dev/'resource0').read_bytes(),
                                                   0x500 + (1-port)*64)[0], 0)

    def test_timeout_is_invalid_and_retained_without_retry(self):
        result = self.capture_with_response(0, 79)
        self.assertFalse(result['capture_succeeded'])
        self.assertEqual(result['error_type'], 'TimeoutError')
        self.assertTrue(result['after']['qsfp_diagnostics'][0]['timed_out'])
        self.assertFalse(result['after']['qsfp_diagnostics'][0]['valid'])
        before = (self.dev / 'resource0').read_bytes()
        result = tool.capture(self.dev, self.library, 0)
        self.assertFalse(result['capture_succeeded'])
        self.assertEqual(result['error_type'], 'ValueError')
        self.assertEqual((self.dev / 'resource0').read_bytes(), before)
        self.assertEqual((self.dev / 'config').read_bytes(), self.config)

    def test_admission_never_issues_snap(self):
        (self.root / 'power/control').write_text('auto')
        with self.assertRaises(ValueError): tool.capture(self.dev, self.library, 0)
        (self.root / 'power/control').write_text('on')
        struct.pack_into('<H', self.config, 4, 4)
        (self.dev / 'config').write_bytes(self.config)
        with self.assertRaises(ValueError): tool.capture(self.dev, self.library, 0)
        struct.pack_into('<H', self.config, 4, 0)
        (self.dev / 'config').write_bytes(self.config)
        (self.dev / 'driver').symlink_to(self.root / 'missing-driver')
        with self.assertRaises(ValueError): tool.capture(self.dev, self.library, 0)
        self.assertEqual((self.dev / 'resource0').read_bytes(), self.bar)

    def test_decode_failure_restores_command_before_any_store(self):
        struct.pack_into('<I', self.bar, 4, 9)
        (self.dev / 'resource0').write_bytes(self.bar)
        with self.assertRaises(ValueError): tool.capture(self.dev, self.library, 0)
        self.assertEqual((self.dev / 'config').read_bytes(), self.config)
        self.assertEqual((self.dev / 'resource0').read_bytes(), self.bar)

    def test_binding_change_before_command_blocks_store(self):
        original_validate = tool.reader.validate_device
        calls = []
        def validate(*args, **kwargs):
            calls.append(1)
            if len(calls) == 2:
                (self.dev / 'driver').symlink_to(self.root / 'unexpected-driver')
            return original_validate(*args, **kwargs)
        with mock.patch.object(tool.reader, 'validate_device', validate):
            result = tool.capture(self.dev, self.library, 0)
        self.assertFalse(result['capture_succeeded'])
        self.assertEqual((self.dev / 'resource0').read_bytes(), self.bar)
        self.assertEqual((self.dev / 'config').read_bytes(), self.config)

    def test_interrupted_capture_restores_command(self):
        with mock.patch.object(tool.control, 'capture_qsfp', side_effect=InterruptedError('signal')):
            with self.assertRaises(InterruptedError):
                tool.capture(self.dev, self.library, 0)
        self.assertEqual((self.dev / 'config').read_bytes(), self.config)
        self.assertEqual((self.dev / 'resource0').read_bytes(), self.bar)

    def test_default_cli_plan_never_opens_device_or_library(self):
        with mock.patch('sys.argv', ['capture-platform-qsfp.py']), \
             mock.patch.object(tool, 'capture', side_effect=AssertionError('hardware')), \
             mock.patch.object(tool.ctypes, 'CDLL', side_effect=AssertionError('library')), \
             contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(tool.main(), 0)


if __name__ == '__main__':
    unittest.main()
