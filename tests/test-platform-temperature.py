#!/usr/bin/env python3
"""Temperature directory/ordered capture without a device mapping."""
import importlib.util
from pathlib import Path
import struct
import sys
import unittest

spec=importlib.util.spec_from_file_location('control',Path(__file__).resolve().parents[1]/'scripts/read-platform-control.py')
c=importlib.util.module_from_spec(spec);spec.loader.exec_module(c)


def fixture(mode='none'):
    data=bytearray(16384)
    for offset,value in {0:0x50544143,4:10,8:64,12:16384,16:0x100,20:9,24:16,
                         28:0x300,0x24:0x400,0x28:16}.items():
        struct.pack_into('<I',data,offset,value)
    for slot in range(9):
        struct.pack_into('<IIII',data,0x100+slot*16,slot+1,1,0,0)
    struct.pack_into('<III',data,0x184,2,7,0x00100400)
    struct.pack_into('<III',data,0x144,1,1,0x00402000)
    for slot,base,length in ((2,0x1000,0x500),(3,0x1500,0x400)):
        if mode=='packets':struct.pack_into('<III',data,0x104+slot*16,4,1,(length<<16)|base)
        if mode=='native':struct.pack_into('<III',data,0x104+slot*16,3,1,(length<<16)|base)
        if mode=='diagnostics':struct.pack_into('<III',data,0x104+slot*16,2,1,(64<<16)|(0x500+(slot-2)*64))
    if mode=='packets':struct.pack_into('<I',data,4,11)
    return data


class TemperatureDirectory(unittest.TestCase):
    def test_optional_qsfp_and_temperature_discovery(self):
        for mode in ('none','native','diagnostics','packets'):
            result=c.decode(fixture(mode))
            self.assertTrue(result['temperature']['requires_ordered_capture'])
            self.assertFalse(result['temperature']['power_measurement'])
            self.assertEqual('qsfp_native' in result,mode=='native')
            self.assertEqual('qsfp_packets' in result,mode=='packets')
            self.assertEqual('qsfp_diagnostics' in result,mode=='diagnostics')

    def test_bad_directory_rejected_before_sensor_reads(self):
        for offset,value in ((4,9),(12,4096),(0x140,7),(0x144,2),(0x148,0),
                             (0x148,5),(0x14c,0x00401904)):
            data=fixture();struct.pack_into('<I',data,offset,value)
            reads=[]
            def read(at):
                reads.append(at)
                return struct.unpack_from('<I',data,at)[0]
            with self.assertRaises(ValueError):c.capture_temperature(read)
            self.assertTrue(all(at<0x2000 for at in reads))


if __name__=='__main__':
    if len(sys.argv)==2:
        data=fixture()
        for line in Path(sys.argv[1]).read_text().splitlines():
            if line.startswith('TEMPERATURE_PERIPHERAL_WORD '):
                _,offset,value=line.split()
                struct.pack_into('<I',data,0x2000+int(offset,16),int(value,16))
        captured=c.capture_temperature(lambda offset:struct.unpack_from('<I',data,offset)[0])
        assert captured['valid'] and captured['temperature_c']==-40 and captured['sample_sequence']==2
        assert captured['source_hz']==1000000 and captured['monitor_hz']==125000000
        assert captured['conversion_timeout_count']==0
        print('TEMPERATURE_PERIPHERAL_HOST_PASS composed_rtl_capture directory units validity')
    else:unittest.main()
