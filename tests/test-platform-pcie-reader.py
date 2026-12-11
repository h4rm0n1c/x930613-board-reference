#!/usr/bin/env python3
"""Admission tests using fake sysfs metadata, never hardware."""
import importlib.util
import struct
import tempfile
from unittest import mock
from pathlib import Path

spec=importlib.util.spec_from_file_location('reader',Path(__file__).resolve().parents[1]/'scripts/read-platform-pcie.py')
reader=importlib.util.module_from_spec(spec); spec.loader.exec_module(reader)
with tempfile.TemporaryDirectory() as directory:
    dev=Path(directory)
    defaults={'vendor':'0x1172','device':'0x0001','class':'0xff0000','resource':'1000 1fff 200\n'}
    config=bytearray(20); struct.pack_into('<I',config,0,0x00011172)
    struct.pack_into('<H',config,4,2); struct.pack_into('<I',config,16,0x1000)
    def reset():
        for name,value in defaults.items(): (dev/name).write_text(value)
        (dev/'config').write_bytes(config)
    reset(); assert reader.validate_device(dev)==0x1000
    window=bytearray(4096); struct.pack_into('<IIII',window,0,0x50544143,3,64,4096)
    (dev/'resource0').write_bytes(window)
    assert reader.capture(dev)==window
    assert (dev/'resource0').read_bytes()==window and (dev/'config').read_bytes()==config
    disabled=bytearray(config); struct.pack_into('<H',disabled,4,0)
    (dev/'config').write_bytes(disabled)
    try: reader.capture(dev)
    except ValueError: pass
    else: raise AssertionError('capture accepted disabled memory decode without explicit opt-in')
    assert reader.capture(dev,temporary_memory_decode=True)==window
    assert (dev/'config').read_bytes()==disabled, 'temporary memory decode was not restored'
    for version in (6, 7, 8, 10):
        struct.pack_into('<I',window,4,version)
        (dev/'resource0').write_bytes(window)
        if version <= 8:
            assert reader.capture(dev,temporary_memory_decode=True)==window
        else:
            try: reader.capture(dev,temporary_memory_decode=True)
            except ValueError: pass
            else: raise AssertionError('unknown ABI accepted')
        assert (dev/'config').read_bytes()==disabled, 'decode changed after ABI admission check'
    # Native ABI09 exposes a separate page, mapped only after validating the
    # initial header and aperture. The exact original command is restored.
    native_window=bytearray(8192)
    struct.pack_into('<IIII',native_window,0,0x50544143,9,64,8192)
    for size,base in ((8192,0x2000),(16777216,0x1000000)):
        native_config=bytearray(disabled);struct.pack_into('<I',native_config,16,base)
        (dev/'config').write_bytes(native_config)
        (dev/'resource').write_text(f'{base:x} {base+size-1:x} 200\n')
        (dev/'resource0').write_bytes(native_window)
        assert reader.capture(dev,temporary_memory_decode=True)==native_window
        assert (dev/'config').read_bytes()==native_config
    # Combined ABI10/11 must work through the real capture transport, not
    # only mocked decoder/workflow snapshots. The command must restore on
    # success and on bad spans, short apertures or changing headers.
    for version in (10,11):
        combined=bytearray(16384)
        struct.pack_into('<IIII',combined,0,0x50544143,version,64,16384)
        struct.pack_into('<I',combined,0x2010,0x12345678)
        combined_config=bytearray(disabled);struct.pack_into('<I',combined_config,16,0x4000)
        (dev/'config').write_bytes(combined_config)
        (dev/'resource').write_text('4000 7fff 200\n')
        (dev/'resource0').write_bytes(combined)
        assert reader.capture(dev,temporary_memory_decode=True)==combined
        assert (dev/'config').read_bytes()==combined_config
        for bad_span in (4096,8192,32768):
            struct.pack_into('<I',combined,12,bad_span)
            (dev/'resource0').write_bytes(combined)
            try:reader.capture(dev,temporary_memory_decode=True)
            except ValueError:pass
            else:raise AssertionError('combined ABI accepted wrong span')
            assert (dev/'config').read_bytes()==combined_config
        struct.pack_into('<I',combined,12,16384)
        (dev/'resource0').write_bytes(combined)
        (dev/'resource').write_text('4000 5fff 200\n')
        try:reader.capture(dev,temporary_memory_decode=True)
        except ValueError:pass
        else:raise AssertionError('combined ABI exceeded assigned aperture')
        assert (dev/'config').read_bytes()==combined_config
    # Reject a header that changes between the bounded prefix and full remap.
    (dev/'resource').write_text('4000 7fff 200\n')
    (dev/'resource0').write_bytes(combined)
    original_mmap=reader.mmap.mmap
    maps=[]
    def changed_header(*args,**kwargs):
        maps.append(args[1])
        if len(maps)==2:
            altered=bytearray(combined);struct.pack_into('<I',altered,4,10)
            (dev/'resource0').write_bytes(altered)
        return original_mmap(*args,**kwargs)
    with mock.patch.object(reader.mmap,'mmap',side_effect=changed_header):
        try:reader.capture(dev,temporary_memory_decode=True)
        except ValueError as error:assert 'header changed' in str(error)
        else:raise AssertionError('changed combined header accepted')
    assert maps==[4096,16384]
    assert (dev/'config').read_bytes()==combined_config
    # A valid header cannot authorize an out-of-aperture mapping.
    (dev/'config').write_bytes(disabled)
    (dev/'resource').write_text(defaults['resource'])
    try: reader.capture(dev,temporary_memory_decode=True)
    except ValueError: pass
    else: raise AssertionError('native control span exceeded BAR assignment')
    assert (dev/'config').read_bytes()==disabled
    struct.pack_into('<I',window,4,3)
    (dev/'resource0').write_bytes(bytes(4096))
    try: reader.capture(dev,temporary_memory_decode=True)
    except ValueError: pass
    else: raise AssertionError('invalid BAR contents accepted with temporary decode')
    assert (dev/'config').read_bytes()==disabled, 'memory decode was not restored after failed capture'
    (dev/'resource0').write_bytes(window)
    with (dev/'config').open('r+b') as f:
        f.seek(4); f.write(struct.pack('<H',4))
    try: reader.capture(dev,temporary_memory_decode=True)
    except ValueError: pass
    else: raise AssertionError('capture accepted bus mastering')
    assert struct.unpack_from('<H',(dev/'config').read_bytes(),4)[0]==4
    # An all-ones header means the endpoint did not answer: no command restore,
    # so no further config access to it.
    (dev/'config').write_bytes(disabled)
    (dev/'resource0').write_bytes(b'\xff'*4096)
    with mock.patch.object(reader,'set_command',wraps=reader.set_command) as spy:
        try: reader.capture(dev,temporary_memory_decode=True)
        except OSError as error: assert 'all ones' in str(error)
        else: raise AssertionError('all-ones BAR accepted')
    assert spy.call_count==1, 'command restore attempted on a dead endpoint'
    reset()
    (dev/'resource0').write_bytes(bytes(4096))
    try: reader.capture(dev)
    except ValueError: pass
    else: raise AssertionError('unrecognized BAR contents accepted')
    for name,value in [('vendor','0x9005'),('device','0x1234'),('class','0x010400'),
                       ('resource','1000 100f 200\n'),('resource','0 fff 200\n'),
                       ('resource','1000 1fff 2200\n')]:
        reset(); (dev/name).write_text(value)
        try: reader.validate_device(dev)
        except ValueError: pass
        else: raise AssertionError('unsafe metadata accepted')
    for offset,fmt,value in [(0,'<I',0xffffffff),(4,'<H',0),(4,'<H',6),(16,'<I',0x2000)]:
        reset(); bad=bytearray(config); struct.pack_into(fmt,bad,offset,value)
        (dev/'config').write_bytes(bad)
        try: reader.validate_device(dev)
        except ValueError: pass
        else: raise AssertionError('unsafe configuration accepted')
    reset(); (dev/'driver').symlink_to(dev/'missing-driver')
    try: reader.validate_device(dev)
    except ValueError: pass
    else: raise AssertionError('bound driver accepted')
import mmap as _mmap, os as _os, random as _random
with tempfile.NamedTemporaryFile() as _f:
    _blob=bytes(_random.Random(7).getrandbits(8) for _ in range(16384)); _f.write(_blob); _f.flush()
    _fd=_os.open(_f.name,_os.O_RDONLY)
    try:
        with _mmap.mmap(_fd,16384,flags=_mmap.MAP_SHARED,prot=_mmap.PROT_READ) as _mm:
            for _n in (16,4096,16384):
                if reader.read_dwords(_mm,_n) != _blob[:_n]: raise AssertionError('dword copy mismatch')
    finally: _os.close(_fd)
print('PLATFORM_PCIE_READER_PASS identity aperture decode DMA_off driver_ownership temporary_MSE_restore ABI_0_11 bounded_remap unknown_ABI_reject dead_endpoint_no_restore dword_only_copy')
