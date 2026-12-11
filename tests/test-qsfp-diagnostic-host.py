#!/usr/bin/env python3
"""Exercise production QSFP command helper with ordered fake MMIO, no hardware."""
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('control', Path(__file__).resolve().parents[1] /
                                             'scripts/read-platform-control.py')
control = importlib.util.module_from_spec(spec)
spec.loader.exec_module(control)


class Device:
    def __init__(self, port=0, mode='success'):
        self.base = 0x500 + port * 64
        directory = 0x120 + port * 16
        self.words = {0: 0x50544143, 4: 8, 12: 4096,
                      directory: port + 3, directory + 4: 2, directory + 8: 1,
                      directory + 12: (64 << 16) | self.base,
                      self.base + 4: 15, self.base + 8: 0xffffffff,
                      self.base + 12: 0}
        self.words.update({self.base + 16 + n * 4: n + 19 for n in range(5)})
        self.mode = mode
        self.pending = False
        self.polls = 0
        self.writes = []

    def write(self, offset, value):
        self.writes.append((offset, value))
        if (offset, value) != (self.base, 0x534e4150):
            raise AssertionError('unexpected hardware write')
        self.pending = True

    def read(self, offset):
        if self.pending:
            # Posted command only commits once flushed by a read.
            self.pending = False
            self.words[self.base + 4] = 31
            if self.mode != 'reject':
                self.words[self.base + 8] = 0
            else:
                self.words[self.base + 12] += 1
        if offset == self.base + 4 and self.writes:
            self.polls += 1
            if self.polls >= 3:
                self.words[offset] = 79 if self.mode == 'timeout' else (31 if self.mode == 'stuck' else 47)
        if self.mode == 'concurrent' and offset == self.base + 32:
            self.words[self.base + 8] = 1
        return self.words.get(offset, 0)


class CaptureTests(unittest.TestCase):
    def test_both_ports_sequence_wrap_and_ordered_capture(self):
        for port in (0, 1):
            dev = Device(port)
            result = control.capture_qsfp(dev.read, dev.write, port)
            self.assertEqual(result['raw_words'], [19, 20, 21, 22, 23])
            self.assertEqual(result['capture_sequence'], 0)
            self.assertTrue(result['applicability_unverified'])
            self.assertEqual(dev.writes, [(dev.base, 0x534e4150)])

    def test_no_writes_on_unavailable_or_wrong_interface(self):
        for offset, value in ((4, 7), (0x504, 31), (0x504, 79), (0x504, 0), (0x128, 7)):
            dev = Device(); dev.words[offset] = value
            with self.assertRaises(ValueError):
                control.capture_qsfp(dev.read, dev.write, 0)
            self.assertEqual(dev.writes, [])

    def test_rejection_timeout_busy_and_concurrent_writer(self):
        for mode, error in (('reject', RuntimeError), ('timeout', TimeoutError),
                            ('stuck', TimeoutError), ('concurrent', RuntimeError)):
            dev = Device(mode=mode)
            with self.assertRaises(error):
                control.capture_qsfp(dev.read, dev.write, 0, poll_limit=5)
            self.assertEqual(len(dev.writes), 1)

    def test_argument_limits(self):
        for port, limit in ((2, 1), (True, 1), (0, 0), (0, 100001)):
            dev = Device()
            with self.assertRaises(ValueError):
                control.capture_qsfp(dev.read, dev.write, port, limit)
            self.assertEqual(dev.writes, [])


if __name__ == '__main__':
    unittest.main()
