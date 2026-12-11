# QSFP and Ethernet

CONFIRMED on this card: all eight logical transceiver paths operate through a DAC between the two cages.
The measured mapping is TX lane n to RX lane n XOR 4.
Both four-lane directions operate concurrently.
CONFIRMED on this card: printed NIC uses the QSFP0 management bus.
Printed Switch uses the QSFP1 management bus.
The experiment left the DAC connected only to NIC.
NIC acknowledged address `0x50`; the empty Switch cage did not.
This identifies management buses, not an independent serial-lane-to-cage measurement.

The earlier test record calls the cable Ubiquiti `UACC-DAC-QSFP28-0.5M`.
A later NIC EEPROM capture declares vendor Ubiquiti, part `DAC-QSFP28-0.5M`, revision A3.
Both identification checksums pass.
The printed/product name and EEPROM part string are separate records.
Its QSFP28 product name does not establish 100-GbE operation on this card.
The measured raw lane rate is 10.3125 Gb/s.

Serial pins by QSFP port, lanes 0 to 3 (CONFIRMED raw-lane function on this card):

| Port | RX+ | RX- | TX+ | TX- |
| --- | --- | --- | --- | --- |
| QSFP0 (NIC management bus) | V2, T2, P2, M2 | V1, T1, P1, M1 | U4, R4, N4, L4 | U3, R3, N3, L3 |
| QSFP1 (Switch management bus) | K2, H2, F2, D2 | K1, H1, F1, D1 | J4, G4, E4, C4 | J3, G3, E3, C3 |

The port names come from the board constraints.
Which serial group feeds which physical cage is not independently measured.
The QSFP reference clock is T7 / T6.
Evidence: [pin register](../docs/PIN_MAP.md), [cage mapping](../docs/QSFP_CAGE_MAPPING.md).

The raw PRBS test transferred approximately 2.475 trillion bits over 30 seconds.
It reported zero bit errors and zero lost locks.
Lease expiry and rearming were also measured.
This is bounded evidence, not a lifetime reliability claim.

The packet design uses eight independent 10GBASE-R lane paths.
It is not bonded 40-GbE.
The measured packet test transferred 4,352 correct frames over 34 active intervals.
Thirty-three strict batches passed.
One later batch retained a lane-7 RX drop that existed before its active test interval.
All active intervals passed their payload, FCS, count, and new-error checks.
The later combined trial passes eight more batches and 1,024 correct frames.
All eight batches pass retained and active-interval checks.
They report no prior or new errors.
The between-session drop mechanism from the earlier image remains UNVERIFIED.
Preserve that failure record.

The native transceiver boundary uses 80 bits at 128.90625 MHz.
A separate small status boundary avoids wide asynchronous status paths.
The packet XGMII boundary uses 64 bits at 156.25 MHz.
Its PLL ratio is 8/33 from the nominal 644.53125-MHz source.
Keep the ADC clock separate.
Do not feed an unrelated PCS clock directly into the MAC.

| Printed cage | Reference group | SCL | SDA |
| --- | --- | --- | --- |
| NIC | QSFP0 | AB24 | AC24 |
| Switch | QSFP1 | AA25 | AB25 |

The successful read directions agree with the QSF, not the older workbook.
Module presence, select, reset, low-power and interrupt routes remain UNKNOWN.
The finite identity observer performs 103 guarded pointer reads without page or control writes.
It rejects unsupported identity, not-ready state, unexpected page state, and transport errors.
Module memory declarations do not qualify wider interoperability.
Evidence: [October 26 evidence register](../evidence/2026-10-26/findings.json).
Working passive DAC traffic does not prove optical-module management support.

Evidence: [packet integration](../docs/ENGINEERING_2026-10-18_PACKET_BANK.md), [PRBS soak](../docs/ENGINEERING_2026-10-18_QSFP_SOAK.md), and [packet lifecycle checkpoint](../docs/checkpoints/2026-10-19-packet-lifecycle-dac.json).
