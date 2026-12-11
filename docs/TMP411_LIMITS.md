# TMP411A limits and alarm configuration

2026-10-25. **CONFIRMED on our card:** two complete configuration captures
match. The host read only documented registers at address `0x4c`.

## Configured values

| Setting | Captured value | Interpretation |
| --- | --- | --- |
| Local high / low | `05=55,16=00` / `06=00,17=00` | 85°C / 0°C |
| Remote high / low | `07=55,13=00` / `08=00,14=00` | 85°C / 0°C |
| Local / remote THERM | `20=55` / `19=55` | Both85°C |
| THERM hysteresis | `21=0a` | 10°C; nominal release boundary75°C |
| Configuration | `03=00` | ALERT unmasked, continuous conversion, interrupt mode, standard range |
| Conversion rate | `04=08` | 8 conversions/s |
| Local resolution | `1a=1c` | 9 bits,0.5°C steps |
| Remote resolution | Fixed by device | 12 bits,0.0625°C steps |
| Consecutive alert / timeout | `22=81` | One out-of-limit measurement; SMBus timeout enabled |
| N-factor correction | `18=00` | Signed adjustment0; nominal effective factor1.008 |
| Manufacturer / device | `fe=55,ff=12` | Matches the previously identified TMP411A |

The contemporaneous temperature words report29.5°C local and32.375°C remote.
Remote physical location and absolute accuracy remain unqualified.

The values match the documented reset defaults in TI table8-1. This does not
identify who last configured the device or prove it was never changed.
The high ALERT and THERM limits are equal. This configuration has no separate
lower high-temperature warning setpoint.

## Decode details

Configuration bits7/6/5/2 select ALERT masking, shutdown, ALERT/THERM2 mode
and extended range. All are clear in this capture.

Limit fractions occupy the upper nibble of their low-byte registers. Hysteresis
is an unsigned temperature difference; extended-range offset does not apply.
The documented hysteresis gives a75°C THERM release boundary. The physical
assertion and release transitions were not exercised.

Consecutive-alert bits are bits3:1 of register22. Encodings000/001/011/111
select1/2/3/4 measurements, respectively. Bit0 is fixed1; bit7 enables timeout.
Thus81 selects one measurement, not two. The filter does not delay status-bit
updates; it qualifies ALERT assertion.

N-factor correction is signed two's complement. TI's nominal formula gives
`n_eff = 1.008 * 300 / (300 - adjustment)`. Adjustment0 gives1.008. This is
a device-model parameter, not a measured characteristic of the board's diode.

**Vendor-defined applicability:** additive offset registers11/12 are supported
only on TMP411E/TMP411DE. The user-confirmed marking `T411A` identifies variantA,
so these registers were not read or treated as zero offset. Device ID12 alone
does not distinguish theA andE variants.

Primary source: TI TMP411/TMP411D SBOS383E, table8-1 and sections7.3.4,
8.6–8.9,8.11–8.12. Original PDF, including notices, remains at
`<corpus>/docs/u5-monitor-20261021/tmp411.pdf`.
The new archive records its hash; no vendor document was modified.

## Access and validation

The fixed host procedure reads identity before and after the captures. Each
pass reads16 configuration/limit bytes; all32 values match between passes.
The current temperature words use the documented coherent two-byte reads.
No status02 read, alert-response, one-shot, reset or register-data write ran.
Only command-pointer bytes required for documented reads were transmitted.

The procedure checks the I801 adapter, absence of a sensor kernel owner and
running ABI07 management ownership. It uses no FORCE access. The temporary
`i2c-dev` module is removed after closing the device. The MSI control driver,
at24 binding and RAID mount remain unchanged. No FPGA reload, PCIe recovery,
DMA command or persistent write occurred.

Reader syntax and five saved-data test groups pass. They cover measured values,
fractional/extended limits, unsigned hysteresis, all four filter encodings,
signed N-factor correction, operating modes and malformed/unstable captures.
No production code changed; Quartus compilation and the full portable suite
were not rerun for this bounded host read and documentation update.

Durable raw transactions, decoded values, reader, decoder, fixtures and hashes:
`<corpus>/docs/tmp411-limits-20261025/`.

## Acceptance boundary

These are configured sensor setpoints. Safe board operating limits, alarm-pin
PCB routes, shutdown action and end-to-end thermal protection remain **UNKNOWN**
or **UNVERIFIED**. Do not use85°C as an accepted board operating limit.
The BRD1 remote-board-temperature qualification flag remains false.
