# PCIe link capability readback — 2026-10-17

**CONFIRMED by a read-only host read:** the live ABI 0.7 endpoint at
`0000:02:00.0` is Gen1-only in its current image. It advertises maximum
2.5 GT/s and x8; it negotiates 2.5 GT/s x1. The upstream root port advertises
5.0 GT/s and x16, with a current 2.5 GT/s x1 link. PCI command is `0x0000`,
BARs are assigned but disabled, and the endpoint is unbound. No config-space
writes, BAR accesses, retraining, JTAG operation, or programming occurred.

The saved `lspci -vv` output and sysfs link attributes are at
`<archive>`;
`lspci-link-state.txt` SHA256 is
`59c12c95a8437ded0d9796581ec320179f92e923d2572bcdcdf3ff565a4523fb`.
The PCIe root port still reports sticky `SDES` and `RxErr` AER status from
earlier trials; the endpoint's AER status is clear. No status bits were cleared.
Endpoint HIP `DLActive` and root-port `DLActive` still disagree, as noted in
the platform integration record.

This readback does not contradict the earlier **CONFIRMED** Gen1 x1 operating
results. It establishes that this particular live image cannot train at Gen2:
its PCIe capability advertises Gen1 as the maximum. A vendor-pattern Gen2 x1
candidate was previously built with positive four-corner timing and loaded,
but remained at x0; the prior experiment is recorded in
[PLATFORM_INTEGRATION](PLATFORM_INTEGRATION.md). The Gen2 host root-port target
was restored to 2.5 GT/s after that trial.

The next useful PCIe step is a source/build comparison of the Gen2 candidate
with the installed Stratix V Gen2 reference, then a diagnostic image that
captures LTSSM, PERST#, HIP reset, PLL lock and transceiver-reconfiguration
state together. Do not use the Gen2 capability as a current card feature or
repeat an uninstrumented Gen2 load. Existing Gen2 timing and x0-link evidence
remain separate from the current Gen1 image.
