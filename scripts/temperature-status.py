#!/usr/bin/env python3
"""Pure local TMP1 protocol decoder. No device mapping or hardware transport."""

SIGNATURE=0x31504d54


def capture(read32, retries=4):
    """Caller supplies ordered reads, excludes reset, and owns the device.

    Offsets are local to the optional telemetry capability, not host BAR
    addresses. No hardware-qualified image yet advertises this register block.
    """
    if type(retries) is not int or not 1 <= retries <= 32:
        raise ValueError('invalid temperature retry limit')
    if [read32(0),read32(4)] != [SIGNATURE,1]:
        raise ValueError('unsupported temperature register interface')
    monitor_hz,source_hz=read32(8),read32(12)
    stale,allowance=read32(0x24),read32(0x28)
    if not (0 < monitor_hz <= 0xffffffff and source_hz in (500000,1000000) and
            1 < stale <= 0xffffffff and 0 <= allowance < stale):
        raise ValueError('invalid temperature timing descriptors')
    for _ in range(retries):
        sequence=read32(0x14)
        word=read32(0x10)
        age=read32(0x18)
        timeout_count=read32(0x1c)
        clock_age=read32(0x20)
        after=read32(0x10)
        final_sequence=read32(0x14)
        if sequence != final_sequence or word != after:
            continue
        if not 0 <= word < 1<<25 or not all(0 <= n <= 0xffffffff for n in
                (sequence,age,timeout_count,clock_age)):
            raise ValueError('invalid temperature data or reserved bits')
        raw=(word>>8)&255
        temperature=(word>>16)&511
        if temperature&256:temperature-=512
        if temperature != raw-128:
            raise ValueError('temperature transfer function mismatch')
        valid=bool(word&1)
        in_range=bool(word&2)
        clock_live=bool(word&16)
        recovery=bool(word&128)
        if valid and (not clock_live or recovery or age>=stale or word&8):
            raise ValueError('inconsistent temperature validity')
        if in_range != (valid and -40 <= temperature <= 100):
            raise ValueError('inconsistent characterized-range flag')
        return {'interface':'TMP1','valid':valid,'raw_code':raw,
            'temperature_c':temperature if valid else None,
            'within_characterized_range':in_range,
            'specified_accuracy_c':8 if in_range else None,
            'sample_sequence':sequence,'sample_age_cycles':age,
            'sample_age_seconds':age/monitor_hz,'monitor_hz':monitor_hz,
            'source_hz':source_hz,'stale_limit_cycles':stale,
            'age_includes_capture_allowance_cycles':allowance,
            'conversion_busy':bool(word&4),'conversion_timed_out':bool(word&8),
            'conversion_timeout_count':timeout_count,'clock_live':clock_live,
            'clock_age_cycles':clock_age,'capture_pending':bool(word&32),
            'capture_timed_out':bool(word&64),'recovery_pending':recovery,
            'power_measurement_available':False}
    raise RuntimeError('temperature changed during every bounded read attempt')
