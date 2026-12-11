# Native80 lease expiry and full-duplex soak — 2026-10-18

**CONFIRMED on our card:** same measured SOF
`115c2112540cd95ad44e4ad9ad059d22027af2b30768941686c9637cac9d81bc`,
Gen2 x1 ABI10 control, no DMA or persistent writes. The prior exact-image
pin/clock/timing/bundle/coverage review remains unchanged. This step separately
reviewed extended host behavior, then ran
`build/native80-soak-trial-toap1eih/` with frozen host/helper hashes and its
own rollback procedure. Full portable validation passed in MCP job
`fpga-mcp-job-_rw5n4k_` before loading.

## Hardware observations

1. Mask255 was armed, then no renewal was issued for 1.25 s against a 1 s
   hardware lease. Armed mask changed 255 -> 0, RX/expiry state 1 -> 3:
   TX permission was revoked, RX retained, expiry reported. Fault/rejection
   counters stayed zero. The operation STOP then quiesced the service.
2. A fresh operation on the same image rearmed mask255 and completed a
   30.008535-second host interval with 147 ARM submissions/renewals. Thirty
   coherent counted intervals across all eight receivers checked
   **2,475,199,396,320 bits**, with **zero bit errors and zero lost locks**.
   Each lane checked about 309.4 billion bits. Nominal per-lane estimates
   range 10.312543900–10.312544636 Gbit/s using the nominal 125-MHz monitor.
   This is not an external frequency measurement or Ethernet payload rate.
3. Valid die samples stayed at 35 C during the soak (31 C at enumeration),
   without timeout. Sensor characterized accuracy remains +/-8 C. These
   readings and a temporary below-60 C lab guard are not a production thermal
   policy or power measurement.
4. STOP, final Gen2 x1 link and platform readiness passed. ABI07 rollback
   restored Gen1 x1 READY, two bad pages / 1,048,574 usable, fresh allocation
   ID zero, invalid owned-page window, PCI command zero and root policy auto.
   Adaptec owner/mount were preserved. Kernel delta contains normal rescan/BAR
   messages with no new AER/RAID fault.

No internal serial loopback was enabled. The user-installed DAC joins the
cages, and all eight already-measured logical lane pairs carried traffic.
Thirty seconds is a bounded integrity/recovery milestone, not long BER or
production qualification. Firmware/PHY/packet reset/removal remains separate.

## Host guard and its evidence boundary

The extended tool checks current permission and lease-expired status before
renewal, and refuses another ARM after a half-lease scheduling gap. It watches
fault/rejection counters, timestamped telemetry and per-interval PRBS validity,
lock, polarity and checked/error/loss deltas. The existing ordered C MMIO
allowlist is unchanged. Outer session cleanup attempts STOP and restores exact
PCI command state on success/failure. Hardware lease expiry remains effective
if the process/SSH disappears.

Post-trial review identified another possible host scheduling gap: ARM itself
could be delayed after its precheck, then return with a newly rearmed lease.
The maintained tool now checks the ARM completion time as well, so such a
round trip is explicitly failed rather than labelled continuous success.
A new fake-clock case covers delays on both initial and subsequent ARM.
**The physical trial used the frozen earlier host code** in its archive; do
not associate its exact host-manifest hash with this subsequent refinement.
Its actual 30 counted intervals and zero error/loss results remain measured.
Current source passes 24 native transport/protocol tests and 12 extended
fake-clock cases; the final full-suite job for the additional deadline guard
is `fpga-mcp-job-zyqrc45f`; it completed with exit 0.

Even completion-time checks are observations, not an atomic hardware
renew-if-still-armed command. A future production interface should distinguish
initial arming from conditional renewal with session identity, so an expired
session cannot be silently recreated by a delayed host command. No live host
freeze, process kill or PCIe fault was injected in this trial.

Maintained checkpoint (internal record, not published).
Hash-verified archives:
`<archive>` and
`<archive>`.
Packet development proceeds separately in ETHERNET_PACKET_PATH (internal record, not published).
