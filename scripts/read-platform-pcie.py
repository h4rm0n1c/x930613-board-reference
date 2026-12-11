#!/usr/bin/env python3
"""Guarded Linux BAR0 capture; optional temporary memory-decode enable only."""
import argparse
import importlib.util
import json
import mmap
import os
import re
import struct
import sys
import time
from pathlib import Path

TRACE=False

def trace(msg):
    # Step log for the Gen3 command-write fault: flushed so the last line
    # before a hang survives.
    if TRACE:
        print(f'TRACE {time.monotonic():.6f} {msg}', file=sys.stderr, flush=True)

def config_command(dev):
    with (dev/'config').open('rb') as f:
        config=f.read(20)
    if len(config)<20 or struct.unpack_from('<I',config)[0] != 0x00011172:
        raise ValueError('nonresponsive or unexpected PCI configuration')
    return config, struct.unpack_from('<H',config,4)[0]

def validate_device(dev, allow_memory_decode_disabled=False, allow_temperature_bar=False):
    for name, expected in {'vendor':'0x1172', 'device':'0x0001', 'class':'0xff0000'}.items():
        if (dev/name).read_text().strip() != expected:
            raise ValueError('unexpected prototype PCI identity/class')
    if (dev/'driver').exists() or (dev/'driver').is_symlink():
        raise ValueError('a driver owns this function')
    base, end, flags = (int(v,16) for v in (dev/'resource').read_text().splitlines()[0].split())
    sizes = (4096, 8192, 16777216) + ((16384,) if allow_temperature_bar else ())
    if not base or end-base+1 not in sizes or base % (end-base+1) or not flags & 0x200 or flags & 0x2000:
        raise ValueError('BAR0 must match a supported assigned non-prefetchable aperture')
    parent_resource=dev.resolve().parent/'resource'
    if parent_resource.is_file():
        windows=[tuple(int(v,16) for v in line.split()) for line in parent_resource.read_text().splitlines()]
        if not any(f & 0x200 and not f & 0x2000 and lo <= base <= end <= hi for lo,hi,f in windows):
            raise ValueError('BAR0 is outside the upstream bridge memory window')
    trace('validate: config read')
    config,command=config_command(dev)
    trace(f'validate: config read done command=0x{command:04x}')
    bar=struct.unpack_from('<I',config,16)[0]
    if command & 4:
        raise ValueError('bus mastering must remain disabled')
    if not command & 2 and not allow_memory_decode_disabled:
        raise ValueError('memory decode must be enabled')
    if bar & 15 or bar != base:
        raise ValueError('BAR0 config does not match Linux assignment')
    return base

def set_command(dev, command):
    with (dev/'config').open('r+b', buffering=0) as f:
        f.seek(4)
        trace(f'set_command: write 0x{command:04x}')
        if f.write(struct.pack('<H',command)) != 2:
            raise OSError('short write updating PCI command register')
        trace('set_command: write returned')
        f.seek(4)
        observed=f.read(2)
        trace(f'set_command: readback {observed.hex()}')
    if observed != struct.pack('<H',command):
        raise OSError('PCI command register did not retain requested value')

def read_dwords(mm, length):
    # Gen3 RXM (altpcieav_dma_rxm.sv) completes only 1-DW reads and aborts
    # wider ones; a plain mm[:] memcpy issues 8-32 byte loads and killed the
    # card on 2026-11-11. CPython reads each 'I' item with one 4-byte load.
    with memoryview(mm) as raw, raw[:length].cast('I') as words:
        return struct.pack(f'<{length//4}I', *[words[i] for i in range(length//4)])

def capture(dev, temporary_memory_decode=False):
    validate_device(dev, allow_memory_decode_disabled=temporary_memory_decode,
                    allow_temperature_bar=True)
    trace('capture: config read')
    _,original_command=config_command(dev)
    trace(f'capture: config read done command=0x{original_command:04x}')
    changed=False
    dead=False
    fd=os.open(dev/'resource0',os.O_RDONLY|os.O_SYNC)
    trace('capture: resource0 opened')
    try:
        if temporary_memory_decode and not original_command & 2:
            # Never enable bus mastering here. Set only PCI_COMMAND_MEMORY and
            # restore the exact original command after this bounded capture.
            changed=True
            set_command(dev,original_command|2)
            _,observed_command=config_command(dev)
            trace(f'capture: command after set 0x{observed_command:04x}')
            if observed_command != original_command|2 or observed_command & 4:
                raise ValueError('PCI command changed unexpectedly before BAR read')
        with mmap.mmap(fd,4096,flags=mmap.MAP_SHARED,prot=mmap.PROT_READ) as mm:
            trace('capture: BAR0 read header')
            magic,version,header,span=struct.unpack('<IIII',read_dwords(mm,16))
            trace(f'capture: BAR0 header magic=0x{magic:08x} version={version} span={span}')
            if magic == 0xFFFFFFFF:
                # The read did not complete with data. Touch nothing more on this
                # endpoint; the caller removes it and disables the root link.
                dead=True
                raise OSError('BAR0 read returned all ones; endpoint not responding')
            if magic != 0x50544143 or version not in range(1,12):
                raise ValueError('unsupported CATP platform ABI')
            expected_span=16384 if version >= 10 else 8192 if version == 9 else 4096
            if span != expected_span or header != 64:
                raise ValueError('invalid control header/span')
            if span == 4096:
                return read_dwords(mm,4096)
        base,end,_=(int(v,16) for v in (dev/'resource').read_text().splitlines()[0].split())
        if end-base+1 < span:
            raise ValueError('control span exceeds BAR0')
        with mmap.mmap(fd,span,flags=mmap.MAP_SHARED,prot=mmap.PROT_READ) as mm:
            if struct.unpack('<IIII',read_dwords(mm,16)) != (magic,version,header,span):
                raise ValueError('control header changed during capture')
            return read_dwords(mm,span)

    finally:
        try:
            os.close(fd)
        finally:
            if changed and not dead:
                set_command(dev,original_command)
                _,restored=config_command(dev)
                if restored != original_command:
                    raise OSError('PCI command register did not restore exactly')

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('bdf',help='explicit function, e.g. 0000:02:00.0')
    parser.add_argument('--output',type=Path,help='save capture on the host')
    parser.add_argument('--temporary-memory-decode',action='store_true',
                        help='temporarily set PCI memory decode with bus mastering off, then restore it')
    parser.add_argument('--trace',action='store_true',help='log each step with a timestamp to stderr')
    args=parser.parse_args()
    global TRACE
    TRACE=args.trace
    trace('start')
    if not re.fullmatch(r'[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-7]',args.bdf):
        parser.error('invalid PCI BDF')
    spec=importlib.util.spec_from_file_location('control',Path(__file__).with_name('read-platform-control.py'))
    control=importlib.util.module_from_spec(spec); spec.loader.exec_module(control)
    try:
        data=capture(Path('/sys/bus/pci/devices')/args.bdf.lower(),
                     temporary_memory_decode=args.temporary_memory_decode)
        trace(f'capture done, {len(data)} bytes')
        result=control.decode(data)
        if args.output: args.output.write_bytes(data)
        print(json.dumps(result,indent=2))
    except (OSError,ValueError,IndexError) as exc:
        parser.exit(1,f'ERROR: {exc}\n')

if __name__=='__main__': main()
