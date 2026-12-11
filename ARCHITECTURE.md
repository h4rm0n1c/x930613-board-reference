# Architecture

This page shows the card as measured and the board-support platform built for it.
Labels follow [the evidence rules](manual/00-scope.md).
Details and sources are in [the card dossier](docs/CARD_DOSSIER.md) and [the pin map](docs/PIN_MAP.md).

## Card

```mermaid
flowchart LR
  subgraph Host
    RC[PCIe root port, x16 slot]
    USB[USB host]
  end
  subgraph Card["X930613-001"]
    FPGA["Stratix V 5SGSMD5K1F40C1"]
    X0["PCIe hard IP X0, AV38 lanes"]
    X202["PCIe hard IP X202, AV2 lanes"]
    DDR["DDR3, 72 bits: 64 data + 8 ECC"]
    Q0[QSFP0 cage]
    Q1[QSFP1 cage]
    FT[FT232H JTAG]
    FL[32 MiB configuration flash]
    MB["Management buses: TMP411, FRU EEPROM, IDT8N4Q001, PI6CEQ20200, monitor"]
  end
  RC -- "full slot: Gen3 x8 measured" --- X0
  RC -. "lane-0 riser only: x1 measured" .- X202
  X0 --- FPGA
  X202 --- FPGA
  FPGA --- DDR
  FPGA --- Q0
  FPGA --- Q1
  USB --- FT --- FPGA
  FPGA --- FL
  FPGA --- MB
```

| Block | State on our card |
| --- | --- |
| Hard IP X0 (AV38 group) | CONFIRMED: Gen2 x8 and Gen3 x8 links in the full x16 slot, 240 of 240 samples, with transceiver settings that this release withholds; with Quartus defaults UNTESTED |
| Hard IP X202 (AV2 group) | CONFIRMED on a lane-0 riser at x1; not the full-slot path (INFERRED) |
| x8/x8 bifurcation | UNVERIFIED: the second root function did not appear in our host |
| DDR3 with ECC | CONFIRMED: calibration, ECC counters and full-capacity qualification |
| QSFP cages | CONFIRMED: eight raw lanes with a DAC loopback and PRBS; management bus mapping |
| Configuration flash | CONFIRMED: two matching read-only backups; this project never writes it |

## Platform

The platform is the common board-service layer.
Applications attach to it through documented interfaces.
The control interface is defined in [the control ABI](docs/CONTROL_ABI.md).

```mermaid
flowchart TB
  HIP["PCIe hard IP X0 (Intel IP, generated locally)"] --> BAR0["BAR0: platform control registers"]
  HIP --> DMAG["DMA operation gate"]
  BAR0 --> SUP["Platform supervisor: discovery, capabilities, health"]
  BAR0 --> EV["Event queue and MSI"]
  DMAG --> MEM["DDR memory service"]
  subgraph MEM_S["Memory service"]
    MEM --> ALLOC["Page allocator and ownership leases"]
    MEM --> BAD["Bad-page map and runtime retirement"]
    MEM --> ECC["ECC counters and first-failure capture"]
  end
  MEM --> EMIF["DDR3 EMIF (Intel IP, generated locally)"]
  SUP --> TEMP["On-die temperature service"]
  SUP --> QSFPD["QSFP diagnostics and packet service"]
  SUP --> MGMT["Board telemetry (BRD1)"]
```

| Rule | Reason |
| --- | --- |
| Every DMA request passes the operation gate | Unowned, retired or stale pages are refused before memory access |
| Capabilities describe the loaded image | Host tools must not assume a function from register presence |
| Events retain the first failure | Recovery needs the original cause, not the last symptom |
| Intel IP is generated at build time | No vendor IP is distributed; see [BUILD.md](BUILD.md) |

## Host side

| Component | Path | Role |
| --- | --- | --- |
| Lab control driver | `host/linux/catapult-control/` | Control and event MSI for the platform ABI; lab use only |
| Readers | `scripts/read-platform-*.py` | Bounded, documented register reads |
| Udev rules | `host/udev/` | Device permissions |

The driver is not a production DMA driver.
The [GoblinDMA](https://github.com/h4rm0n1c/goblindma) repository contains the DMA engine and its user-space library.
