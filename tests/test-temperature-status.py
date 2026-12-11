#!/usr/bin/env python3
"""Pure TMP1 read protocol, plus optional capture from the actual RTL fixture."""
import importlib.util
from pathlib import Path
import sys
import unittest

spec=importlib.util.spec_from_file_location('temperature',Path(__file__).resolve().parents[1]/'scripts/temperature-status.py')
t=importlib.util.module_from_spec(spec);spec.loader.exec_module(t)


def sample(raw=213,valid=True):
    flags=16 | int(valid) | (2 if valid and 88<=raw<=228 else 0)
    return {0:t.SIGNATURE,4:1,8:125000000,12:1000000,
        0x10:flags | raw<<8 | ((raw-128)&511)<<16,
        0x14:11,0x18:125125,0x1c:3,0x20:0,0x24:250000000,0x28:125000}


class TemperatureTests(unittest.TestCase):
    def test_valid_negative_hot_and_invalid_are_distinct(self):
        for raw,expected,in_range in ((213,85,True),(88,-40,True),(229,101,False)):
            row=t.capture(sample(raw).__getitem__)
            self.assertEqual(row['temperature_c'],expected)
            self.assertEqual(row['within_characterized_range'],in_range)
            self.assertEqual(row['specified_accuracy_c'],8 if in_range else None)
        row=t.capture(sample(valid=False).__getitem__)
        self.assertFalse(row['valid']);self.assertIsNone(row['temperature_c'])
        self.assertEqual(row['sample_age_seconds'],125125/125000000)
        self.assertEqual(row['conversion_timeout_count'],3)
        self.assertFalse(row['power_measurement_available'])

    def test_sequence_change_and_same_sequence_invalidation_retry(self):
        for invalidation in (False,True):
            data=sample();reads=0
            def read(offset):
                nonlocal reads
                if offset==0x10:
                    reads+=1
                    if reads==2:
                        if invalidation:data[0x10]=sample(valid=False)[0x10]
                        else:data[0x14]+=1
                return data[offset]
            result=t.capture(read)
            self.assertEqual(result['valid'],not invalidation)
            self.assertGreaterEqual(reads,4)

    def test_corruption_descriptors_and_inconsistent_validity_rejected(self):
        for offset,value in ((0,0),(4,2),(8,0),(12,2000000),(0x24,1),
                (0x28,250000000),(0x10,sample()[0x10]|1<<31),
                (0x10,sample()[0x10]^1<<16),
                (0x10,sample()[0x10]&~16),(0x18,250000000)):
            data=sample();data[offset]=value
            with self.assertRaises(ValueError):t.capture(data.__getitem__)
        with self.assertRaises(ValueError):t.capture(sample().__getitem__,True)

    def test_never_coherent_has_bounded_retries(self):
        data=sample();count=0
        def read(offset):
            nonlocal count
            count+=1
            if offset==0x14:data[offset]+=1
            return data[offset]
        with self.assertRaises(RuntimeError):t.capture(read,retries=3)
        self.assertEqual(count,6+3*7)


if __name__=='__main__':
    if len(sys.argv)==2:
        data={int(a,16):int(b,16) for line in Path(sys.argv[1]).read_text().splitlines()
              if line.startswith('TEMPERATURE_REGISTER_WORD ')
              for _,a,b in [line.split()]}
        row=t.capture(data.__getitem__)
        assert row['valid'] and row['temperature_c']==-40 and row['sample_sequence']==11
        assert row['sample_age_cycles']==125125 and row['conversion_timeout_count']==3
        print('TEMPERATURE_RTL_HOST_CAPTURE_PASS negative_units validity sequence age timeout_history')
    else:unittest.main()
