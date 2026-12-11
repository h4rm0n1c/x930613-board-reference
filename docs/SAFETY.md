# Operational boundaries

| Class | Examples | Entry points |
| --- | --- | --- |
| SAFE / READ-ONLY | tool versions, lsusb, jtagconfig, standalone jtag_scan_tool, lint/simulation, Quartus compile, report inspection, understood identification reads | `make check`, `make doctor`, `make sim`, `make pcie-reconfig-reset-sim`, `make quartus-smoke`, `make jtag-scan` |
| VOLATILE HARDWARE CHANGE | JTAG `.sof` loading changes live FPGA configuration; BAR0 test temporarily changes PCI config and LED PIO; VFIO DMA tests enable bus mastering only for isolated mapped buffers; DMA reset writes the IP's soft-reset control twice | `make pcie-bar0-test`, `make pcie-dma-map-test`, `make pcie-dma-test`, and `make pcie-dma-reset` are explicit hardware actions and restore PCI config; DMA timeouts may require a host reboot to recover the HIP |
| PERSISTENT / DESTRUCTIVE | flash erase/write, EEPROM writes, unknown I2C writes, persistent firmware replacement | Explicit user instruction required; absent from this repository |

Read-only describes board state: tools may create host logs or start the JTAG
service. JTAG detection interacts with the TAP and should not race another user of
the cable. Compilation never validates electrical safety. **Never load the generic
Quartus smoke image:** its pins and timing are not board constrained.

`make` displays help. Ordinary checks neither load volatile configuration nor write
persistent state. Quartus compile for the PCIe1 lane-group probe used a
build-local upstream process preload to expose a hidden HIP; no installed
Quartus binary or file was modified. That workaround is documented in
[VALIDATION](../VALIDATION.md).

Before future modification, preserve configuration flash, FRU/EEPROM, understood
I2C inventory and other board state. Capture only through an understood safe read;
no dump is authorized by the existence of a directory. Keep originals under
`<corpus>/firmware/our-card/`, hash them with SHA256,
record card identity, UTC time, exact command/tool revision, read method and logs;
make separate working copies. Never overwrite the only copy. Community firmware
belongs in the sibling `community/` directory and is not a backup of our card.
