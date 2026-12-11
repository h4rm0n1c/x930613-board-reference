# Hardware requirements

This page lists the equipment for the hardware procedures in [TESTING.md](TESTING.md).
Host checks and simulations need no card.

## Card

| Item | Requirement | Our configuration |
| --- | --- | --- |
| Board | Microsoft X930613-001 (Storey Peak) | One card, also marked HP 861309-001 Rev B |
| FPGA | Stratix V 5SGSMD5K1F40C1 | JTAG ID `029070DD` |
| Configuration flash | Leave unchanged | Two matching read-only backups exist |

Results are from one card.
Other board revisions and Pikes Peak cards are not tested.
Compare the pin map and the card dossier before you use another board.

## Host and slot

| Item | Requirement | Notes |
| --- | --- | --- |
| Slot | Full-length x16 slot that supplies x8 or more at Gen2 or Gen3 | Hard IP X0 links in this slot; COMMUNITY-CONFIRMED: it uses edge lanes 8 to 15 |
| BIOS slot speed | Gen3 for Gen3 tests | A Gen2 BIOS setting limits every image to 5 GT/s |
| Lane-0 riser | Optional | Reaches only hard IP X202, at x1; it omits the SMBus contacts |
| IOMMU | Enabled, with the card in its own group | The DMA tests use VFIO |
| Operating system | Linux with VFIO and kernel headers | Release checks ran on Debian 13, kernel 6.12; hardware records give their own host state |
| Recovery access | A second path to the host, such as a serial or network console | A stalled endpoint can stall host cores |

Bifurcation into two x8 links is not demonstrated.
With the BIOS set to x8x8, the second root function did not appear in our host.

## Cooling and power

| Item | Requirement |
| --- | --- |
| Airflow | Forced airflow through the card heatsink during every load |
| Temperature check | Read a valid FPGA temperature before a sustained test |
| Power | Slot power; check that the host slot can supply the card's load |

The card has a passive heatsink.
No tested fan curve or thermal limit exists for it.

## Cables and modules

| Item | Use | Tested part |
| --- | --- | --- |
| USB cable to the on-card FT232H | JTAG and volatile configuration | The card has internal USB J3 and external USB CN1 |
| Direct-attach copper cable | Loopback between the two cages | Passive Ubiquiti `DAC-QSFP28-0.5M`, revision A3 |
| QSFP+ module EEPROM | Management reads | Read only |

## Software for hardware access

See the hardware access tools in [DEPENDENCIES.md](DEPENDENCIES.md).
