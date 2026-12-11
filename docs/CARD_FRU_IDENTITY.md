# Card FRU identity

Decoded2026-10-25 from the saved2026-10-22 capture of our X930613-001.
**CONFIRMED on saved card data:** the common header and Product Info area
checksums pass. No hardware access or EEPROM write occurred during this decode.

## Identity fields

| Standard field | Display value | Encoded length |
| --- | --- | --- |
| Manufacturer | Microsoft | 9 bytes |
| Product name | SPFPGA | 6 bytes |
| Product part/model number | X930613-001 | 11 bytes |
| Product version | 2.0 | 3 bytes |
| Product serial number | 06137S125376370A | 17 bytes, including one trailing space |
| Asset tag | 0000000 | 7 bytes |
| FRU file ID | 0 | 2 bytes, including one trailing space |
| Custom field1 | A | 2 bytes, including one trailing space |
| Custom field2 | N/A | 3 bytes |

Display values remove trailing ASCII spaces only. The archive preserves each
field's exact text, bytes, type/length and relative offset. No leading spaces,
internal characters or zero digits were removed.

Product version2.0 is the EEPROM's product-version string. Physical PCB revision
remains a separate identification. Custom fieldsA andN/A have **UNKNOWN**
vendor meanings; no revision or component identity is assigned to them.
The zero-filled asset tag and file ID are literal stored values. Their
assignment conventions are not established by this capture.

## Areas and encoding

| Item | Value |
| --- | --- |
| Common-header bytes | `01 00 00 00 01 00 00 fe` |
| Common-header checksum | FE; eight-byte sum modulo256 is0 |
| Internal Use area | Absent |
| Chassis Info area | Absent |
| Board Info area | Absent |
| Product Info area | Offset8 from common header; length80 bytes |
| MultiRecord area | Absent |
| Product format version | 1 |
| Language | Code19hex/25decimal, English |
| String encoding | Type3,8-bit ASCII + Latin1 |
| Field count | Seven standard fields and two custom fields |
| End marker | C1 at relative offset80 |
| Area padding | Six zero bytes at offsets81..86 |
| Product checksum | 86 at relative offset87; area sum modulo256 is0 |

The common header declares no Board Info area. A standard manufacturing
date/time field is therefore absent. No date was inferred from the serial
number. This FRU has no chassis serial or MultiRecord power specification.
Hardware capacity and electrical limits must come from their own evidence.

The [IPMI FRU specification](https://www.intel.com/content/dam/www/public/us/en/documents/specification-updates/ipmi-platform-mgt-fru-info-storage-def-v1-0-rev-1-3-spec-update.pdf),
v1.0 revision1.3, sections8,12,13 and15, defines the area structure,
standard field order and encoding. Both language codes0 and25 designate English.
The original PDF and notices are preserved in the external evidence archive.

## Capture and alignment

The primary file is a16,384-byte current-address EEPROM read stream from U16's
address0x51. The original acquisition record (internal record, not published)
documents pointer-free reads and restored at24 ownership. It sent no EEPROM
pointer or data writes.

Primary capture SHA-256:
`70eac5e41af6d5faa8fba294c56abcc8de14bcb91f4fb03684e35b73d7a20cfe`.

The unique valid common header begins at raw-stream offset13295. All88 FRU
bytes fit before the captured stream ends. The decoder therefore reads the
entire record directly from the primary capture, using relative offsets.

The previously aligned derivative is exactly the primary stream rotated at13295.
Its SHA-256 is
`2d346c06fe3974ebd3ed7f0cfca63d98f1f29a8245659da501b3d8580d94a9a2`.
Assigning its header to absolute EEPROM offset0 and treating the capture as one
16-KiB revolution remain **INFERRED**, as documented in the acquisition record.
Neither inference is required to decode these88 contiguous FRU bytes.
Unpopulated FRU areas and blank EEPROM bytes do not establish settings ownership.

## Verification and replay

The original manifest hashes pass for both binary files, prior decoded JSON
and prior decoder. The new bounded decoder independently checks header/version,
area bounds/checksum, language, field lengths, terminator and zero padding.
All nine raw field values agree with the earlier extraction.

Five fixture groups pass: expected identity/padding, checksum corruption,
truncation/field bounds/terminator, unsupported layout/language, and primary-hash
and alignment checks. The decoder deliberately supports this English,type3,
product-only record; it is not a general FRU implementation.

Durable raw files, decoded offsets/values, decoder, fixtures, source provenance
and SHA256 manifest:
`<corpus>/docs/card-fru-identity-20261025/`.

Offline replay in the archive's `records/` directory:

```sh
python3 decode-card-fru.py eeprom-current-stream.bin
python3 test-decode.py
```

No production code or build flow changed. Quartus, full portable tests and live
checks were not run for this saved-file analysis. No driver state was changed.
