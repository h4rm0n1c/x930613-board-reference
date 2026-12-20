# Reusable Ethernet packet path — current evidence and integration choice

The measured raw PMA service remains the recovery/qualification design. It
carries all eight 10.3125-Gbit/s streams through the DAC, but it does not
implement Ethernet. Four separate 10GBASE-R links are also not a bonded
40GBASE-R link: the latter needs its own lane distribution, alignment markers,
deskew and PCS/MAC integration. Both remain within the whole-card target.

## Offline progress, not card validation

Exact-device dual-group hard-PCS generation now passes under Quartus 25.1 in
`build/qsfp-baser-clockcomp7-ismgniq0/`. Its generated wrapper confirms per
lane: 64-bit data, nine TX control bits, ten RX control bits, separate 10G PCS
clock outputs/core clock inputs, and TX data-valid. Its parameter name
`66-bit fabric width` must not be interpreted as an exposed 66-bit data port.
Generated parameters enable 64b/66b coding/decoding, scrambling/descrambling
and receive block synchronization. Rate/reference remain 10.3125 Gbit/s and
644.53125 MHz; the two four-channel groups retain shared reconfiguration and
independent TX reset controls. **UNVERIFIED:** fitting, physical clock rates,
reset release, FIFO operation and frame traffic on this configuration.

The first generation failed because BASE-R requires RX FIFO `clk_comp` rather
than the generic default `phase_comp`. The second failed because `clk_comp`
requires partially-empty threshold 7 rather than default 2. Both failures are
preserved in `build/qsfp-baser-generation-qacoqs10/` and
`build/qsfp-baser-clockcomp-el_djmh7/`; neither was fitted/loaded. The third
recipe explicitly sets both values and generates successfully without changing
installed Quartus sources. `generation-review.json` records generated values,
ports and recipe identity. Block-lock/error reporting still needs an exact
register/clock contract before integration.

A separate unmodified legacy MIT `eth_mac_10g` passes direct XGMII loopback in
Icarus and Verilator at its 64-bit interface. The fixture checks exact bytes
for frame lengths 60, 61, 64, 127, 512 and 1514, including last-word byte enables,
then injects a wire-data bit flip and requires bad-FCS indication on that frame.
Evidence is in `build/ethernet-mac-loopback-vk2016p3/`. This tests the MAC
candidate only: no PCS, serializer, clock crossing or card was in that loop.
No third-party RTL has been copied into the repository; the new owned lane wrapper references the exact external MAC files by a hash manifest.

## Selected next integration boundary

Use the installed native hard BASE-R PCS for the first packet-capable lane
mode, paired with a pinned, reviewed MAC behind XGMII. This avoids inventing a
soft 80-to-66 gearbox or assuming a soft PHY's 64-bit/header interface accepts
our current 80-bit raw word. The existing raw service is a separate build mode;
dynamic switching between raw PMA and PCS is not assumed. Start with the
measured logical lane pairs, preserve all other board services, and make actual
mode/lane capabilities discoverable. A future bonded-40G mode stays a separate
acceptance row and must not be reported merely by summing independent links.

The legacy MIT MAC is a concrete candidate, with source and licenses preserved
at revision `77320a9471d19c7dd383914bc049e02d9f4f1ffb`. It is deprecated upstream;
maintenance, warning review and regression ownership become ours if adopted.
Its successor Taxi is separately evaluated and pinned but has different stated
licensing. Do not substitute it without reviewing the actual modules selected.
Source URLs/hashes are in CORPUS (not published) and the external manifest.

Application clients should receive complete, validated frames through a
versioned streaming interface: 64-bit data, byte keep, valid/ready, end-of-frame,
port/lane identity and explicit error/drop counters. TX must buffer complete
frames before handing them to the MAC to avoid underflow when an application
stalls. The candidate MAC RX has no backpressure input; a frame FIFO must
absorb ingress, commit only after length/FCS checks, and discard whole frames
on overflow or error. Do not expose a partially accepted damaged frame as a
successful application packet. Reset/link loss must flush uncertain frames
and leave PCIe/DDR/telemetry available. PTP/pause features stay reported absent
until deliberately integrated and tested.

Before any new SOF: resolve exact control-bit mapping from applicable vendor
source/manual, PCS clock generation/routing and FIFO resets; add lane-local
block-lock/BER/error publication; simulate frame FIFO overflow, backpressure,
CRC rejection, reset/link loss and recovery; synthesize/fit the full composed
design and review all pins/clocks/coverage/bundles again. The successful raw
SOF is not timing or hardware evidence for this new configuration.

The vendor guide's indexed 10G PCS tables identify BASE-R TX data-valid tied
high and separate data/control semantics. The PDF download endpoint returned
HTTP403 locally and the alternate primary URL redirected to404; no downloaded
manual is claimed. Primary indexed source:
[Altera Transceiver PHY IP Core User Guide](https://cdrdv2-public.intel.com/654671/ug-01080-1_8.pdf).
Installed generator validation plus exact generated HDL provide the local
configuration evidence; unresolved electrical/clock details remain unverified.

The host link remains PCIe Gen2 x1 in the target deployment. It cannot drain
all eight Ethernet lanes at line rate; the demonstrator must support local
FPGA consumers, explicit pacing or counted whole-frame drops under host
backpressure. A bounded queue must never imply unlimited buffering. Initial
on-chip frame queues can keep packet service independent of DDR qualification;
any later DDR-backed queue must use allocator-owned healthy pages and runtime
retirement/error handling. This extends the existing card services rather than
bypassing them for networking.

Offline recipe, generated HDL/parameter review, preserved failed attempts,
MAC fixture, both simulator wire captures and independent CRC32 results are
hash-verified at
`<archive>`.


## Owned source integration now available

The store-and-forward queue and lane MAC wrapper now exist in
`hardware/ethernet/rtl/`. Paired simulation covers complete application packet
flow, CRC rejection, whole-frame overflow and link-loss recovery, in addition
to the standalone MAC tests above. The hard-PCS frontend connects all eight
64-bit data/control/status groups; its 143 generated ports and tagged packing
pass both simulators. The proven generation recipe is now authoritative at
`hardware/ethernet/ip/create_baser_probe.tcl`.

See [packet stream contract](PACKET_STREAM_INTERFACE.md) for capacity,
backpressure, cancellation, counters and clock ownership. These are source-
level components, not a new host-visible or loaded packet-mode design.
Isolated Quartus synthesis passed before whole-card composition: both queues
infer 1,024 x 73-bit synchronous simple-dual-port RAM, totaling 149,504
block-memory bits and zero MLAB bits; the lane has 918 registers and zero DSPs.
There is no fit or timing result. The frozen wrapper differs from current
source only by subsequently explicit unused MAC output connections, recorded
in its provenance diff. Shared packet capabilities/CSRs, clock/reset constraints and
board permission/health integration remain required before fitting/loading.


Validation: `make packet-frame-queue-sim`, `make ethernet-packet-sim`, the
143-port BASE-R contract/paired packing check, and full host-only `make check`
(job `fpga-mcp-job-8l3hjocc`, exit 0) pass. Exact synthesis snapshot/report:
`build/ethernet-packet-lane-map-d2858eva/`; final MAC-lane simulation:
`build/ethernet-packet-lane.v6Vozd/`; queue regression:
`build/packet-frame-queue.ORMCQH/`; BASE-R contract:
`build/qsfp-baser-contract-3pmxrgix/`.

The subsequent source-only `ethernet_packet_bank` composes all eight MAC lanes
with independent admission qualification, clock watchdogs and coherent health
snapshots. Its [engineering record](ENGINEERING_2026-10-18_PACKET_BANK.md)
tracks fault/recovery tests and simulator workflow corrections. This adds
lane-local application admission/health, not physical TX authorization or a
host-visible packet peripheral. The generated frontend, board policy, shared
CSRs and full timing review were still required at that checkpoint.

The subsequent [packet service](QSFP_PACKET_ABI.md) joins the generated BASE-R
frontend, board TX policy, packet bank, host-visible capture registers and
bounded demonstration clients. Paired service simulation passes against real
MACs and a modeled XGMII DAC boundary. Composed generation and package-pin
checks pass. The first composed fit completed but failed timing; review found
an inhibit crossing and wrong XGMII clock feedback. The corrected design uses
a reference-derived156.25-MHz shared fabric PLL. Fresh fit/qualification and
physical packet behavior remain pending.
See the [active engineering record](ENGINEERING_2026-10-18_PACKET_SERVICE.md).
