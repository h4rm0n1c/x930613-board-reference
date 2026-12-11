# Sensor fault status and DAC identification

2026-10-25. Current on-card checks use the identified NIC management bus and
host SMBus. Evidence contexts distinguish physical observations from fixtures.

## TMP411 status result

Subsequent [limits/configuration capture](TMP411_LIMITS.md) records85°C high
and THERM setpoints,0°C low limits,10°C hysteresis and unmasked ALERT.
It also qualifies theA/E variant distinction for additive-offset registers.

**CONFIRMED on our card:** three status reads return `0x80`. Only ADC BUSY is
set. OPEN and all temperature comparator flags are clear in these samples.
Manufacturer/device reads return `55/12`; configuration stays `00`, rate `08`.
Local temperature is 29.5°C. Remote readings are 32.6875, 32.75 and 32.625°C.
The samples are separated by at least 250 ms. Individual temperature words use
the documented coherent two-byte read; status and temperatures are sequential.

The remote channel reports no open-circuit indication in this observation.
Its physical sensing location, absolute accuracy and complete fault coverage
remain **UNKNOWN**. No diode was disconnected or fault injected. The BRD1
remote-board-temperature qualification flag remains false.

**CONFIRMED in TI definitions:** register `02` is read-only, but reading it
clears inactive latched alarm flags. The first returned status was saved before
later reads. OPEN reports detection since the last status read; BUSY is not an
alarm. No alert-response command, limit/configuration write or reset was sent.
Source: TMP411 SBOS383E section8.5, locally preserved at
`<corpus>/docs/u5-monitor-20261021/tmp411.pdf`.

The fixed host script accesses only unclaimed TMP411 address `0x4c` on the
identified I801 adapter. It uses ordinary ownership checks, without FORCE.
The running ABI07 image has no active management master. The temporary
`i2c-dev` module was removed after closing the device. No FPGA reload was
needed for this sensor check. The FRU's at24 binding was left intact.

**CONFIRMED in saved-data fixtures:** all256 status values decode with the
OPEN bit suppressing usable remote diagnostic temperature. Shutdown also
suppresses usable readings. Extended-range conversion is covered. A clear
OPEN bit does not qualify physical location or rule out every diode fault.

## DAC reader contract

The NIC cage is [QSF QSFP0, SCL AB24/SDA AC24](QSFP_CAGE_MAPPING.md).
The new finite observer uses the existing bounded pointer-read engine with an
explicit compile-time QSFP identification profile. The default sensor
whitelist is unchanged. Neither profile has a peripheral data-write path.

The observer accepts only address `0x50`, byte reads at `0/1/2/127` and
`128..223`. It excludes interrupt, control and password ranges. It reads lower
identifier/revision/status/page, then96 identification bytes, then rechecks
page/status/identifier. This is103 total requests, with no retry.

Only SFF-8636 QSFP+/QSFP28 identifiers `0d/11` are accepted. Data_Not_Ready
stops capture. On a paged device, a nonzero selected page stops capture;
the observer never writes page selection. Flat-memory state and identifier
must remain consistent. Any transport error stops further requests.

After capture, the bus remains released. An8-bit JTAG source selects report
pages only; it cannot launch, reset or alter a bus operation. Each report page
is read twice and compared. The host verifies completion, STOP/error status,
page echo, unchanged final header, padding and identification checksums.

This reads EEPROM declarations. It does not qualify cable interoperability,
line rate, thermal limits or operation through the disconnected Switch end.
A read transaction changes the module's internal address pointer. No EEPROM
data, page, module-control, sensor-configuration or clock setting is written.

Source: preserved SNIA SFF-8636 rev2.12, sections6.2.2,6.2.11 and6.3;
`<corpus>/docs/qsfp-current-read-20261021/SFF-8636-rev2.12.pdf`.
CC_BASE equals the low byte of the sum of bytes128..190. CC_EXT covers192..222.
The stored checksum bytes are191 and223, respectively.

## DAC identification result

**CONFIRMED on the connected NIC cable end:** all103 reads complete, all
report pairs match, final header stays fixed, and both identification checksums pass.

| Field | EEPROM value |
| --- | --- |
| Manufacturer | Ubiquiti Inc. |
| Part number | DAC-QSFP28-0.5M |
| Revision | A3 |
| Serial | <redacted-serial> |
| Date code | 251030; declared date2025-10-30 |
| Vendor OUI | 24:5a:4c |
| Identifier | 11, QSFP28; lower and upper identifiers agree |
| Revision compliance | 08 |
| Memory | Flat; page reads0 before and after capture |
| Connector | 23, no separable connector |
| Technology | A, unequalized copper cable |
| Nominal signalling | 25.75GBd per lane from the extended-rate field |
| Extended compliance | 0B |
| CC_BASE / CC_EXT | Both pass |

The part number declares0.5m. Byte146 is1 in one-metre units; SFF-8636
requires cables shorter than one metre to report1. This is rounded declaration,
not a measured one-metre cable. The saved decoder's `copper_length_m` field
contains this encoded whole-metre value. Bytes140/222 advertise nominal rate,
not a measured clock.

The [primary SFF-8024 table](https://members.snia.org/document/dl/26714)
defines0B as100GBASE-CR4,25GBASE-CR CA-25G-L or50GBASE-CR2 with RS FEC.
The original R4.13.2 draft document is retained with URL, hash and notices in the
evidence archive. This code does not prove every listed mode was tested.
Our earlier physical10.3125Gbit/s lane trials remain separate evidence.
No100GbE,25GbE or50GbE interoperability test ran in this identification pass.

## Offline evidence

The six composed acquisition cases pass Icarus and Verilator: full capture,
wrong page, address NACK, unsupported identifier, not-ready status and changed
memory model. Report selection leaves capture and bus state unchanged.
The whitelist fixture rejects539 unsafe requests before START. Saved-data
fixtures also reject malformed capture, unstable identity and invalid pages,
and retain checksum failures as invalid identification integrity.

The exact-part eight-worker compile succeeds in167.32s. The fit uses2,640
registers,567 pins, no block memory and no DSP. All32 timing summaries are
positive. The565 pad/bank/pull checks pass. Exactly two physical open-drain
outputs use4mA/slow; LED0 is the sole ordinary push-pull output. Other pads
remain inputs. Only reserved JTAG paths lack external timing constraints.
The two synthesis warnings concern retained passive registers and JTAG
primitive connectivity; the fitter reports no warnings.

SOF SHA-256:
`858c6ecad23bb4d22ae08a6dc8607414fcc54878e481dea9abfcd8dccee14026`.
Assembler USERCODE: `02849CE6`.

Working evidence: `build/peripheral-identity-20261025-of26clf5/`.
The saved-only decoder is decode-peripheral-identity.py (internal record, not published).
Ordinary checks and the named simulation target never contact hardware.

## Recovery and remaining qualification

Before the DAC load, the existing link had narrowed from the earlier Gen1x8
record to Gen1x4. Its cause remains **UNKNOWN**. Root/endpoint configuration
and guarded control access responded. No deliberate retrain preceded the trial.

The exact ABI07 recovery SOF restores READY at Gen1x8, with3 bad pages and
1,048,573 usable pages. The original MSI-plus-watchdog driver is bound again,
command0x0406 and root policy `auto`. BME is enabled for MSI; DMA status was
zero before the trial and before MSI restoration. No DMA command was issued.
Old and new startup event logs are preserved. Adaptec remains on `aacraid`;
RAID remains mounted and at24 remains bound. No persistent storage was written.

The root-port status dumps differ only in negotiated width,x4 to x8. Sticky
AER fields are unchanged and were not cleared. The kernel delta contains
enumeration and driver-binding messages, with no new PCIe or RAID error.
Idle-link width stability remains an acceptance gap.

The shared sensor service still lacks whole-card integration. These finite
checks do not implement continuous remote fault monitoring or module management.

## Final validation and archive

Full portable `make check`, job `fpga-mcp-job-r5i0yvzc`, passes with exit0.
It includes the new paired acquisition/539-request whitelist tests, saved-data
decoder cases and existing default sensor-service regressions. The host-only
suite performs no physical hardware operation. Separate fresh Quartus compile,
fitted review, finite physical capture and exact-image restoration pass above.
The initial Icarus fixture used unsupported `break`; replacing it with a bounded
loop flag resolved the portability failure before either paired run.

Durable source, captures, logs and vendor provenance:
`<corpus>/docs/peripheral-identity-20261025/`.
The archive includes a complete SHA256 manifest. No commit was made.
