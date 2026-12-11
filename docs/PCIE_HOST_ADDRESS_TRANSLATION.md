# Host DMA address translation: source and simulation evidence

**CONFIRMED generated/vendor source and Icarus simulation,2026-10-19.** No
hardware access, translation-register writes or aperture changes. This informs
the future production driver; it does not extend the current diagnostic profile.

The generated bridge exposes21 Avalon address bits and two translation entries,
passing through the low20 bits. Although Qsys records
`CB_A2P_ADDR_MAP_IS_FIXED=1`, `altpciexpav128_app.v` selects fixed translation
only for an older-family list excluding Stratix V. The actual downstream
`FIXED_ADDRESS_TRANS` is0, selecting `altpciexpav128_a2p_vartrans`.

Each1-MiB local window can select a64-bit PCIe base. Local bit20 chooses the
entry, and bits19:0 select its offset. Two zero bases alias the same low host
addresses; the lab helper intentionally uses only the first window. The1-MiB
diagnostic limit is not proof that high host addresses are impossible. The
present profile still advertises and enforces that limit.

The generated BAR2→CRA route starts at0. Vendor CRA decode maps
`0x1000–0x1fff` to translation access. The entries' meaningful low/high32-bit
words are BAR2`0x1000/0x1004` and`0x1008/0x100c`. Low bits1:0 select space:
0 memory32,1 memory64. Base bits below20 are masked except those type bits.
Higher CRA addresses alias the small table; a future driver needs an explicit
register allowlist. These offsets are source evidence, not a live procedure.

The exact generated variable-translation module plus unchanged Intel
`altera_mf.v` RAM model pass Icarus with distinct bases above4 GiB on both
entries, low/high readback, low20-bit offset preservation, end-of-window
addresses and mapping retention across module protocol/pipeline reset.
The table RAM has no wired protocol-reset clear input. This does not qualify
every physical PCIe reset mechanism or configuration reload. A driver must
not assume its reset removes old mappings.

Verilator compiled the same probe but failed table readback (zero instead of
the programmed word). A separately identified simulation-only copy assigning
explicit RAM enable defaults also failed. Cause remains **UNKNOWN**; this is
not a paired-simulator pass or evidence of a card fault. Synthesis inputs were
never modified. Icarus also emits vendor warnings about unsupported asynchronous
RAM input clears; those logs are preserved.

## Practical driver consequences

Allocate/map buffers with Linux DMA APIs and use returned DMA addresses.
Choose aligned window bases and verify each transfer remains in its owned
window. A compact ring/pool can use these windows without requiring low
physical RAM. Larger scattered pools need explicit window/descriptor policy
and possibly a regenerated translation configuration.

Before changing an entry, stop submissions, prove DMA/posted traffic drained
and retain mapping ownership. Low/high writes are not atomic64-bit updates.
Program/read back complete entries while the engine is inactive; admit BME/work
only after capability, ownership and IOMMU checks. Preserve previous contents
and define reset/session lifetime. Never retarget with requests outstanding.

Next acceptance is a separately reviewed, IOMMU-confined high-IOVA transfer
with guards, exact restoration, timeout quarantine and reset tests. The combined
image currently building retains the existing1-MiB profile and zero-base lab
workflow; no high-address experiment has run on the card.

Evidence: `build/pcie-translation-probe-yieki7os/`; source/input hashes,
bench, compatibility experiment, successful Icarus and failed Verilator logs
are archived/hash-verified at
`<archive>`.
Vendor notices are preserved; simulation-copy modifications are recorded.
