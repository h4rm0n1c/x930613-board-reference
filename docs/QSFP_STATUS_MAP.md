# QSFP diagnostic status capture

`qsfp_status_snapshot` is an explicit, one-shot diagnostic capture for the
current shared-controller dual-PHY target. The fitted target uses a 125 MHz
status clock (`STATUS_CLK_KHZ_SV=125.0`), a PHY-only core, and `ENA_KR4=0`.
Starting a capture issues reads in order at word offsets `0x013`, `0x014`,
`0x015`, `0x016`, and `0x017`. These reads are potentially
consuming diagnostic operations, not non-destructive telemetry. There is no
periodic polling and no CSR write path. A successful capture sets
`snapshot_valid`; timeout clears the capture and sets `timed_out`; reset clears
all status and data. The legacy 256-bit output carries five words in bits
`[159:0]`; `[255:160]` are reserved zero.

## Vendor map and read effects

The Intel 40/100GbE MAC and PHY User Guide, document 683473 (2014-12-15),
§3.4, printed p. 102, describes 32-bit word offsets and maps `0x000–0x03F` to
PCS registers, `0x040–0x07F` to low-latency PHY registers, `0x080–0x0FF` to
40GBASE-KR4, and `0x100+` to MAC/example-design registers. It says accesses to
registers absent from a variation have unspecified results. §3.2.18 says the
Stratix V 40G PHY variation may enable KR4 when the **Enable KR4** parameter is
selected. The current design has `ENA_KR4=0`, so KR4 registers are excluded.

| Offset | Guide register / applicability | Documented read effect |
|---|---|---|
| `0x013` | `AM_LOCKS`, virtual-lane alignment-marker status (§3.4.1.2, p. 109). | Read-only; no clear-on-read behavior documented. |
| `0x014` | `RX_AGGREGATE`, lane/PCS aggregate status (§3.4.1.2, p. 109). | Bits `[4:2]` explicitly clear on read; `[1:0]` are status. |
| `0x015` | `FRAMING_ERR` (§3.4.1.3, pp. 109–110). | Bits `[31]` and `[19:0]` explicitly clear on read. |
| `0x016` | `BIP_ERR` (§3.4.1.3, pp. 109–110). | Bits `[19:0]` explicitly clear on read. |
| `0x017` | `PCS_HW_ERR` (§3.4.1.4, p. 110). | Read-only error status; the guide does not specify clear-on-read. |

Offset `0x010` (`IO_LOCKS`) is intentionally excluded: the guide labels it
“For the CAUI-4 configuration only” (§3.4.1.2, p. 109), while this target is
40G 4x10. Its applicability is therefore unsupported by this map.

The old `0x22A/B` pair is `CNTR_TX_ST_LO/HI`, under “TX Packet Statistics,”
printed p. 127; both are RO counters for transmitted frame starts. Since the
guide places MAC/example registers at `0x100+`, this PHY-only capture omits
them. The guide does not explicitly enumerate every address absent from every
PHY-only variation; omission is based on the documented register category.

## Evidence limits

The cited sections were available as official Intel search-index extracted
table text. The 683473 PDF URL
([Intel document 683473](https://www.intel.com/programmable/technical-pdfs/683473.pdf))
currently redirects to Intel's 404 page when fetched directly; the older
683114 PDF URL
([Intel document 683114](https://cdrdv2-public.intel.com/705812/ug_40_100gbe_13_1_2013_11_04-683114-705812.pdf))
returns 403. No local copy was found in the resource archive. Therefore the
side effects above are vendor-documented, but the exact decoder and semantics
in the current Quartus-generated protected CSR remain unverified. This source
change makes no hardware validation claim and does not attempt link bring-up.

## Optional host integration (experimental ABI 0.8)

`make catapult-diag-qsfp-build` combines both logical PHY instances with PCIe1
and the allocator-owned DDR DMA target. This is a build-only target. The new
[host windows](CONTROL_ABI.md#experimental-08-reset-held-qsfp-raw-diagnostics)
are at `0x500` and `0x540`; only an explicit `SNAP` write requests a consuming
capture. A complete result crosses the 125-MHz status domain to PCIe through
`qsfp_diagnostic_cdc`. Stored-word reads never access the PHY. All PCS RX,
PCS TX and PMA resets stay asserted; no host command can release them, and
TX MII inputs/status-write controls remain zero. Candidate serial pins are
unchanged from the separate dual probe; no module sideband pins are driven.

The visible `alt_e40_pma_sv_bridge` decodes `0x040–0x07f` and `0x080–0x0ff`;
its reset-gated read pipeline does **not** establish behavior at the PCS
candidate addresses `0x013–0x017`. Their decoder and response/reset behavior
are inside the protected PHY/CSR. Source inspection alone did not establish whether these diagnostic reads
respond with all resets asserted. The 2026-10-18 physical trial (internal record, not published)
now confirms complete responses for both logical services on our exact image.
It does not establish the protected decoder's field semantics or a fixed-cycle
response guarantee. Timeout remains an explicit,
invalid result; it must not be converted into link-down or healthy-zero data.

Timeout fences further captures until reset. Because PCIe reset does not reset
the protected PHY CSR transaction path, reconfiguration is required before
live capture resumes after a timeout or reset during a pending capture; local
mailbox reset alone cannot prove an untagged late response was drained. The
paired mailbox test covers a late response while fenced and local reset with
an outstanding response. It deliberately drains that response in the model
before a later success; this is not proof of physical reset recovery.

The mailbox now shares the exact Qsys control reset through an explicit
conduit output. Candidate QSF locations are checked in the native Quartus
assignment database before compile; the final fitted pin report still requires
review, and neither check establishes physical cage/lane correspondence.


## Explicit host transport

`make platform-qsfp-snapshot-tool` compiles a small host-only shared library.
`scripts/capture-platform-qsfp.py` defaults to a plan with no hardware access.
An actual capture requires `--allow-consuming-qsfp-snapshot --logical-port 0|1
--output NEW_FILE`. The reviewed supervisor must hold root `0000:00:03.0`
awake and exclude resets, kernel binding and other administrative tools.
The FPGA must be its unbound, BME-off child `0000:02:00.0` with an assigned
4-KiB BAR0; header/capability and per-port admission checks precede SNAP.

The native shim performs aligned volatile 32-bit MMIO with compiler/CPU fences;
its only store operation permits SNAP at `0x500` or `0x540`. The Python tool
uses the existing command/sequence/timeout/coherence protocol, records before
and after captures, and restores the exact PCI command even on an exception.
It never enables BME or accesses DDR, I2C, module controls or reset commands.
An advisory config-file lock excludes this tool's other instances, not an
unrelated root process: exclusive administrative ownership is a trial condition.

A completed raw snapshot is not PHY-map or lane/cage validation. A hardware
timeout is an invalid result and a capture fence, not evidence of a dead cage
or bad DAC. Reconfigure the whole FPGA before another capture on that port;
never try a local reset/retry to bypass an untagged outstanding response.
The host poll bound also returns failure if the status-domain clock stops.
All hardware invocation remains outside ordinary checks and requires a separate
exact-image review. Offline tests cover native access restrictions, both ports,
timeout/no-retry, driver-binding changes, interrupted cleanup and exact MSE
restoration. Both logical services now have physical response evidence (internal record, not published);
that result does not qualify cage routing or link behavior.
