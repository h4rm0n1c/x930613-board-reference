# Cold boot and DAC-installed reset-held captures — 2026-10-18

**CONFIRMED:** after the user powered the host back on with the DAC joining
both cages, Linux enumerated Microsoft `1414:b101` at `02:00.0`. It was unbound,
command zero, no pending transaction, advertised Gen3/x8 and negotiated Gen2 x1.
Its 16-MiB BAR0 and 1-KiB BAR2 differed from our lab endpoint. No unknown BAR
register or configuration-flash access was attempted. **INFERRED:** a persistent
boot path configured this endpoint; the live flash contents and exact image
identity are UNKNOWN. This is not evidence that our volatile image persisted.
Adaptec and JTAG were available. The build bind mount was restored from RAID
before any build-cache use; host init is SysV, not systemd.

The exact previously reviewed reset-held ABI 0.8 SOF
`e394a83f2beeed6e6b5a6b514fa99ea86b8f5b0d39b7912370f89df8327c871e`
was loaded by a separately reviewed volatile-only procedure. Runtime host source
hashes matched the previous qualified capture transport; eight native-transport
and four command-protocol tests passed again. BME remained off. One SNAP per
logical port completed with sequence one, no rejection and no timeout.

| Logical service | Earlier raw words | DAC-installed raw words |
| --- | --- | --- |
| 0 | `[0,8,0,0,14]` | `[0,8,0,0,46]` |
| 1 | `[0,0,0,0,40]` | `[0,8,0,0,40]` |

**Limits:** the power cycle and preceding booted firmware also changed, so
these differences cannot be assigned solely to DAC insertion. Resets stayed
asserted; raw values do not establish lock, lane/cage identity, BER or a cable
fault. No module sideband, I2C or PHY write/reset-release command was used.
This captures the reproducible host/CSR path with the cable physically present,
not an Ethernet loopback. DDR qualification remained ready and allocation ID
zero throughout; no host DMA was attempted.

The procedure restored known ABI 0.7, Gen1 x1 and a fresh qualified session with
two bad pages and 1,048,574 usable pages. Command returned to zero, endpoint
unbound, root power policy `auto`, and Adaptec/mount checks passed. It exited
zero. No reboot or persistent programming was required during the trial.

Archive: `<archive>` contains
cold-boot PCI config, link/identity reports, load review, image/helper hashes,
transport checks, raw before/after JSON, transcript and restoration results.

The next meaningful PHY image should add clock/lock observability and a reviewed
reset sequence, then progress to known patterns and error counters. Official
[guide 683473](https://www.intel.com/programmable/technical-pdfs/683473.pdf),
table42, provides read-only revision and serial/core clock-monitor registers;
its serial frequency is divided from the line rate. It is not a direct board
reference-clock measurement. The installed vendor reset example is a design
reference, not proof of our routing or clock frequency. Evidence notes are in
external corpus `docs/qsfp-dac-coldboot-20261018/`. Avoid another reset-held-only
image as a substitute for that integration work; the cable alone cannot activate
the currently reset-held transmit/receive path.
