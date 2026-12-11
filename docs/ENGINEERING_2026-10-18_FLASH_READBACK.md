# Onboard USB/JTAG configuration-flash readback

User-authorized readback of our installed X930613-001, 2026-10-18.
This is a configuration backup operation, not persistent programming.

## Method and boundaries

The onboard FT232H/MPSSE adapter identifies FPGA JTAG ID `029070DD`.
Quartus 25.1 ships the matching enhanced Serial Flash Loader at
`common/devinfo/programmer/sfl_enhanced_01_029070dd.sof`; its metadata names
`5SGSMD5K1F40`. It was loaded into volatile FPGA SRAM only. No custom compile
or external USB-Blaster was required. The flash compatibility profile is
`MT25QL256` in Active Serial x4 mode; the selected profile is not proof of
an exact fitted commercial part number. Quartus reports silicon ID `0x19`.

A synthetic JIC template was generated offline from the shipped loader.
Only flash **Examine** (`-o e;<output.jic>;MT25QL256`) was requested.
The output template is not a backup; the successful Examine log and changed
saved contents establish the readback. Quartus's generic log phrase
“Start Serial Flash Loader programming” occurs during Examine; the recorded
operation is E, with no flash Program/Erase/security operation requested.
See the [vendor programmer documentation](https://resources.altera.com/quartushelp/20.4/program/pgm/pgm_image.htm)
and [scripting reference](https://cdrdv2-public.intel.com/654662/tclscriptrefmnl.pdf).

The FPGA endpoint was already inaccessible at preflight: cached Linux entry,
root link width zero and DL inactive. This precedes the loader and does not
implicate it. Only the FPGA's sole-child root port `00:03.0` was isolated;
Adaptec `01:00.0` and its mounted RAID remain outside that root. The procedure
contains a finally-path restoring the SHA256-pinned ABI07 SOF, root link,
endpoint enumeration and power policy. Recovery outcome is recorded below.

## Verified duplicate-read evidence

**CONFIRMED:** first Examine completed successfully in 2 min 36 s, with no
Quartus errors or warnings. TLV parsing identifies exactly 33,554,432 flash
bytes after a 12-byte region header. The saved JIC's payload begins at byte
182; this differs from the community JIC's 185-byte prefix. Never strip a
fixed JIC prefix or treat the complete JIC as raw NOR bytes.

The preserved raw dump reverses the bit order independently inside each byte
of the JIC payload. This extraction was first checked against the archived
community raw/JIC pair, with exact equality. Raw first-read SHA256:

`1821593f8430ff4d580cf4c87b58421c1bf114ae5845dc869b4f0d0d93f7c65f`

A second independent Examine completed in 2 min 23 s. Both saved JIC files
are byte-identical (SHA256
`9e570f7140e4f041713291f512c7838cf9f4c78330d92c11df3209384c816a06`),
and both complete raw dumps match byte for byte: zero mismatched bytes.

Both image markers occur at raw offsets `0x80` and `0x1000080`.
The previously tested offline decoder accepts both streams, 21,718 blocks per
image and 43,436 CRC16 passes in total. CRC consistency is not cryptographic
authentication, validated FPGA application behavior or a recovery-flash test.
No derived decode is a programming container.

The complete raw dump differs from the community raw image at 16,921,085
byte positions. It is our own board evidence, not another copy of that archive.
The earlier measured factory cold enumeration was `1414:b101`. Do not
relabel the measured cold-boot result.

## Evidence locations

External corpus:
`<corpus>/firmware/live/20261018-usb-readback/`.
It contains the exact commands, source procedure, synthetic template,
programmer logs, original saved JICs, extracted raw bytes, decoded inspection
outputs and recorded recovery state. Only validated readback outputs are
backups. `examine-template.jic` and `baseline-abi07.sof` are not factory dumps.

The current action does not include flash writes, EEPROM operations, FTDI
configuration changes, I2C access or executing either factory application.

## Restoration and final verification

**CONFIRMED:** exact ABI07 recovery SOF
`8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477`
was loaded into SRAM and Gen1 x1 returned. Startup qualification completed:
READY, two bad pages, 1,048,574 usable pages, fresh allocation result ID zero
and invalid DDR window. PCI command is zero/BME off; root power policy is
`auto`. Adaptec remains bound to `aacraid` and its RAID mount is present.
The ten-line kernel delta contains enumeration/BAR assignment messages and
no new AER, RAID error/reset or I/O-error lines.

Verification: two successful Examine logs, exact duplicate-container/raw
comparison, known-pair extraction fixture, both complete block decodes and
host restoration checks pass. `git diff --check` passes. No repository RTL
or build flow changed; full `make check` was not rerun for these documentation
and external acquisition/analysis files.

Hash-verified acquisition/log/source/document copy:
`<archive>`.
The raw dump is `card-read-1.bin`; the second original read is retained too.
