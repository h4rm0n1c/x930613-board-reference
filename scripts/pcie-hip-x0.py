#!/usr/bin/env python3
"""Retarget a QSF's pcie1_* PCIe ports from HIP X202 (AV2 group) to HIP X0.

In the full x16 slot of our host, our images link on Hard IP HSSIGEN3PCIEHIP_X0_Y12
(bank B0L, AV38 group). Images on X202 (bank B0R) trained Gen1 x8 there in October
2026 but stopped linking by November, when the slot was found set to x8x8 bifurcation.
On X0 with the settings below our probe image holds Gen2 x8 (manual/05-pcie.md).
Port names keep the pcie1_* prefix.

Usage: pcie-hip-x0.py [--xcvr=card|quartus] PROJECT.qsf   (rewrites the file in place)

Rewrites every pcie1_* location on the X202 group, refuses unknown or
already-converted input. With --xcvr=card (the default) it appends six
transceiver settings whose values were decoded from the card's factory image
(manual/05-pcie.md; board VCCR/VCCT rail UNVERIFIED). --xcvr=quartus leaves
the Quartus defaults, as in the 2026-12-12 default-settings image.
The X0 HIP needs no sv_second_pcie_hip LD_PRELOAD shim.
"""
import re
import sys
from pathlib import Path

X202_TO_X0 = {
    # RX+ / RX- lanes 0..7
    'AV2': 'AV38', 'AT2': 'AT38', 'AP2': 'AP38', 'AM2': 'AM38',
    'AH2': 'AH38', 'AF2': 'AF38', 'AD2': 'AD38', 'AB2': 'AB38',
    'AV1': 'AV39', 'AT1': 'AT39', 'AP1': 'AP39', 'AM1': 'AM39',
    'AH1': 'AH39', 'AF1': 'AF39', 'AD1': 'AD39', 'AB1': 'AB39',
    # TX+ / TX- lanes 0..7
    'AU4': 'AU36', 'AR4': 'AR36', 'AN4': 'AN36', 'AL4': 'AL36',
    'AG4': 'AG36', 'AE4': 'AE36', 'AC4': 'AC36', 'AA4': 'AA36',
    'AU3': 'AU37', 'AR3': 'AR37', 'AN3': 'AN37', 'AL3': 'AL37',
    'AG3': 'AG37', 'AE3': 'AE37', 'AC3': 'AC37', 'AA3': 'AA37',
    # Reference clock and PERST#
    'AF6': 'AF34', 'AF5': 'AF35', 'AB28': 'AC28',
}
LOCATION = re.compile(r'^(set_location_assignment PIN_)([A-Z]+[0-9]+)( -to "?pcie1_[^"\s]*"?\s*)$')
LANE = re.compile(r'pcie1_(rx|tx)\[([0-7])\]')
MARKER = '# pcie-hip-x0.py: retargeted to HIP X0 / AV38 group'


def card_settings(lanes):
    out = ['# Transceiver settings decoded from the card\'s factory image (manual/05-pcie.md).',
           'set_instance_assignment -name XCVR_REFCLK_PIN_TERMINATION '
           'DC_COUPLING_EXTERNAL_RESISTOR -to pcie1_refclk']
    for i in sorted(lanes):
        out += [f'set_instance_assignment -name XCVR_VCCR_VCCT_VOLTAGE 1_0V -to "pcie1_rx[{i}]"',
                f'set_instance_assignment -name XCVR_VCCR_VCCT_VOLTAGE 1_0V -to "pcie1_tx[{i}]"',
                f'set_instance_assignment -name XCVR_RX_LINEAR_EQUALIZER_CONTROL 7 -to "pcie1_rx[{i}]"',
                f'set_instance_assignment -name XCVR_RX_EQ_BW_SEL BW_FULL_12P5 -to "pcie1_rx[{i}]"',
                f'set_instance_assignment -name XCVR_TX_PRE_EMP_INV_PRE_TAP ON -to "pcie1_tx[{i}]"']
    return out


def retarget(text, xcvr='card'):
    if MARKER in text:
        raise SystemExit('QSF already retargeted to HIP X0')
    if re.search(r'XCVR_\w+ .*pcie1_', text):
        raise SystemExit('QSF already carries pcie1_* XCVR settings; refusing to mix')
    out, moved, lanes = [], set(), set()
    for line in text.splitlines():
        m = LOCATION.match(line)
        if m:
            old = m.group(2)
            if old not in X202_TO_X0:
                raise SystemExit(f'Unexpected pcie1_* pin {old}: {line}')
            moved.add(old)
            lane = LANE.search(line)
            if lane:
                lanes.add(int(lane.group(2)))
            line = m.group(1) + X202_TO_X0[old] + m.group(3)
        out.append(line)
    required = {'AF6', 'AF5', 'AB28', 'AV2', 'AV1', 'AU4', 'AU3'}
    if not required <= moved:
        raise SystemExit(f'Missing required pcie1_* pins: {sorted(required - moved)}')
    extra = [MARKER] + (card_settings(lanes) if xcvr == 'card' else [])
    return '\n'.join(out + extra) + '\n', len(moved), sorted(lanes)


def main():
    args = sys.argv[1:]
    xcvr = 'card'
    if args and args[0].startswith('--xcvr='):
        xcvr = args.pop(0).split('=', 1)[1]
    if len(args) != 1 or xcvr not in ('card', 'quartus'):
        raise SystemExit(__doc__)
    path = Path(args[0])
    text, moved, lanes = retarget(path.read_text(), xcvr)
    path.write_text(text)
    print(f'pcie-hip-x0: {path}: {moved} pins moved to X0/AV38; lanes {lanes}; '
          + ('card transceiver settings appended' if xcvr == 'card'
             else 'transceiver settings left at Quartus defaults'))


if __name__ == '__main__':
    main()
