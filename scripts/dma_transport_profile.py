#!/usr/bin/env python3
"""Inspect generated stock DMA ports; no tool execution or device access."""
import argparse
import json
from pathlib import Path
import re
import xml.etree.ElementTree as ET


def native_beat_bytes(text):
    modules = re.findall(r'\bmodule\s+pcie_x1_dma_0\s*\(.*?\bendmodule\b', text, re.S)
    if len(modules) != 1:
        raise ValueError('Expected exactly one generated pcie_x1_dma_0 module')
    widths = {}
    for direction, name in (('input', 'read_readdata'), ('output', 'write_writedata'),
                            ('output', 'write_byteenable'), ('output', 'read_burstcount'),
                            ('output', 'write_burstcount')):
        matches = re.findall(r'\b' + direction + r'\s*\[\s*(\d+)\s*:\s*0\s*\]\s*' + name + r'\s*;', modules[0])
        if len(matches) != 1:
            raise ValueError('Unexpected generated DMA port: ' + name)
        widths[name] = int(matches[0]) + 1
    beat = widths['write_byteenable']
    if (beat not in (8, 16) or widths['read_readdata'] != beat * 8 or
            widths['write_writedata'] != beat * 8 or
            widths['read_burstcount'] != 8 or widths['write_burstcount'] != 8):
        raise ValueError('Unsupported or inconsistent generated DMA port widths')
    return beat


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('generated', type=Path)
    parser.add_argument('--expect-qsys', type=Path)
    args = parser.parse_args()
    beat = native_beat_bytes(args.generated.read_text())
    if args.expect_qsys:
        root = ET.parse(args.expect_qsys).getroot()
        parameter = root.find("module[@name='platform_control']/parameter[@name='DDR_DMA_NATIVE_BEAT_BYTES']")
        if parameter is None or int(parameter.get('value'), 0) != beat:
            raise ValueError('Advertised DMA width differs from final generated ports')
    print(json.dumps({'native_beat_bytes': beat, 'max_chunk_bytes': 127 * beat,
                      'control_native': 1 << (11 if beat == 16 else 10),
                      'host_aperture_bytes': 0x100000, 'hardware_access': False}))


if __name__ == '__main__':
    main()
