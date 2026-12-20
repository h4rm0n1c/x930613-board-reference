# First physical host-to-DDR round trip — 2026-10-16

## Result: CONFIRMED, bounded lab trial

The reviewed ABI 0.7 image was loaded over **volatile JTAG**, enumerated at
Gen1 x1, completed startup qualification, and passed one 64-byte
host → allocated DDR page → host transfer. Request ID 1 granted client 1 page 1;
the helper acknowledged it and verified its indexed bad-page-map entry healthy.
Both stock DMA directions completed with status `0x11` (DONE + length reached).
The returned payload, original source, destination tail and full guard page
matched. BME-off, DMA/Avalon idle and PCIe Transactions Pending clear were
confirmed before IOMMU mappings were released. The helper returned exit 0.

This establishes connectivity to physical DDR through an owned healthy page.
It does not establish sustained integrity, throughput, production driver
behavior, live invalid/unowned/retired-page rejection or recovery under DMA faults.
No flash or EEPROM was written.

## Exact image and source boundary

- SOF: `abi07-pipeline-20261015b/build/catapult-diag.eM5hpE/project/catapult_diag.sof`
  beneath `<archive>`.
- SHA256: `8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477`.
- The frozen source manifest, complete compile and original four-corner timing
  are described in the [preceding engineering record](ENGINEERING_2026-10-15_ABI07.md).
  The existing SOF was used; no new synthesis or bitstream substitution occurred.
- Subsequent host code includes the reviewed BME readback fix: responsive exact
  PCI identity and exact command, including MSE/BME, must be read back before
  another BAR operation. All-ones, lost identity, missing MSE and unexpected
  command bits have offline coverage. `make check` passed again on 2026-10-16.
- The source supplement [pcie_pma_testbus_review.sdc](../hardware/platform/constraints/pcie_pma_testbus_review.sdc)
  and review script (not published) were used for an
  additional post-fit four-corner review. They do not change the saved netlist
  or SOF and are not silently part of its original build snapshot.

## Timing classification and limits

The installed vendor SDC explicitly intends PMA testbus clocks to be
asynchronous, but its unescaped `pmatestbussel[0]` filter matches none. The
supplement selects only the existing PCIe testbus clocks at AVMM instances 0,
3 and 6, asserts the exact set, and applies that intended grouping. All four
reviewed corners remain positive; worst setup is +0.033 ns and hold +0.020 ns.
No RX/TX data clock, waveform or broad channel group was exempted.

Generated vendor source identifies channel 4 as the x8 HIP's reserved CGB/ASN
channel without RX PMA; channels 0–3 and 5–8 are data channels. Channel-4 RX data
is omitted from the external PIPE vectors, and its exported RX clock is unused.
Native timing-graph APIs confirm zero outgoing edges from its `clocktopld`
output and 15 clock edges from `observablebyteserdesclock` into same-cell hard
PCS input-check models. Input checks refer to receiver controls such as byte
order and phase-FIFO write disable. Earlier generic fanout-query zero counts
were invalid; they were not used as proof of an absent register cohort.

Channel 4 also has real bonding-control logic and a used central TX clock.
Those remain in scope and were not blanket-exempted. The two generic RX clock
derivation warnings were classified as reserved receive-model limitations for
this **bounded Gen1 x1 trial**, rather than treated as a newly missing fabric
clock. This is a limited engineering decision, not full hard-IP timing signoff.
Generic multi-clock checks on hard PCS/EMIF models and dedicated JTAG I/O remain
limitations; generated DDR-specific timing tables were inspected separately.
The visual LED has no external synchronous capture contract. No fabricated
RX clock or blanket JTAG/RX false path was added to make warnings disappear.

All 169 assigned pin entries, including direction and I/O standard, matched the
preserved ABI 0.6 recovery image. Candidate and recovery SOF hashes were checked
before loading. Recovery image exact source provenance remains UNKNOWN.

## PCIe recovery and runtime power

Initial config reads returned all ones, with an unbound stale function and
inactive link. The expected FPGA remained visible through JTAG. The sole-child
root port `0000:00:03.0` was isolated by setting Link Disable; the stale
`0000:02:00.0` was removed, and Quartus confirmed configuration of ID `029070DD`.
Only this endpoint and root port were changed.

After restoring Link Control, the root port runtime-suspended while unbound
enumeration was being recovered, setting Link Disable again. Holding that port's
`power/control` at `on`, restoring its exact Link Control `0x40`, allowing link
settling and rescanning only bus 02 recovered the function at Gen1 x1. This
directly explains the observed drop during recovery; the initial all-ones state
is consistent with it but was not independently diagnosed before reprogramming.
No unrelated USB/RAID/SSH repair was undertaken.

**Operational prerequisite:** unbound config/BAR tools do not acquire Linux
runtime-PM references. Ensure this root port is awake during such access;
restore its prior policy afterward. Do not treat stale sysfs identity as proof
of responsive config space. A production driver must manage this lifetime.

## Admission, transfer and cleanup evidence

Live control reported ABI 0.7/image `0x02000003`, READY, memory enabled and
degraded-but-usable: 1,048,574 healthy pages and two bad pages for this startup.
Counts are per-start evidence, not an improvement claim over the earlier
three-bad-page capture. DDR capability 0.2 and the real-target presence bit were
ready, with an invalid unopened window, idle allocation ledger/result ID 0,
zero rejected commands and no DMA operation error. Stock DMA registers were
at their generated reset values (all zero except control `0x84`).

The endpoint was bound only to `vfio-pci` in singleton IOMMU group 17. Assigned
BAR0/BAR2 addresses were preserved and verified; MSE was enabled with BME off.
The exact command was:

```sh
python3 scripts/test-pcie-ddr.py --helper build/pcie-ddr-roundtrip \
  --allow-ddr-roundtrip --request-id 1 --previous-result-id 0
```

The host IOVAs were source `0x10000`, destination `0x11000`, guard `0x12000`;
the card-local DDR target was `0x00200000`. Three host pages had the reviewed
IOMMU permissions. No fallback on-chip-memory result was admitted.

After normal helper return, VFIO was unbound, the original empty driver
override and BAR addresses were restored, and PCI command 0 was read back.
Post-test control retained acknowledged allocation 1/page 1, READY memory,
an idle real-DDR window, no rejected commands and no operation error. The stock
DMA then received its documented double-write soft reset with BME off;
status/addresses/length cleared and control returned to `0x84`.

The selected page remains allocated and selected until FPGA reset: ABI 0.7 has
no free or window-disable command. This retained state is explicitly reported.
The root Link Control and original `auto` power policy were restored. Command,
BARs and absence of a driver were verified while the root was awake, before
restoring power policy; later unbound config access may require waking it again.
RAID remained mounted and the expected JTAG ID was present afterward.

## Preserved evidence and next dependency

Detailed logs/captures/review scripts are under the frozen worktree's
`build/continuation-20261016/`, with timing reports in `build/coverage-reviewed/`.
The source, image and evidence are preserved outside disposable builds at
`<archive>`.

Next acceptance is a repeatable host service with explicit power/reset,
allocation lifetime and failure recovery, plus controlled live rejection of
invalid/unowned/retired access. Queued DMA, bursts, interrupts and throughput
follow. Both QSFP groups, telemetry, boot/settings and GPIO remain visible in
the whole-card plan (not published).
