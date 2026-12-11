# GoblinDMA evolution and shared DDR

CONFIRMED (card): GoblinDMA v1.5 provides the current data transport.
The v2, revision-2, 2.5 and whole-system designs are proposals or models with different dates and contracts.
No fitted v2 engine or card result establishes their predicted rates.
The AV1 target froze the measured v1.5 engine; later sharing proposals remain useful for other applications.

## Measured v1.5 baseline

CONFIRMED (saved card logs, 0CzORQ): all 36 single-direction sweep records passed payload comparison.
For 16 MiB transfers, median H2C/C2H rates were (card figure omitted) with 4 KiB descriptors.
With 16 MiB descriptors, the medians were (card figure omitted).
Large descriptors amortize the serialized fetch and completion overhead.
The stall-split experiment is a separate run and has slightly different medians.

| Descriptor | Dir | Card MB/s | Model, no DDR stall | Model, DDR front end | Line-port stall: card / model | Fast-path stall: card / model | Active per line: card / model |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 4 KiB | H2C | 1,230 | 1,235 (+0.4 %) | 1,214 (−1.3 %) | 28.8 / 23.2 | 23.9 / 18.0 | 7.81 / 7.55 |
| 4 KiB | C2H | 1,953 | 1,928 (−1.3 %) | 1,905 (−2.5 %) | 17.3 / 19.8 | 11.4 / 10.2 | 3.89 / 3.72 |
| 64 KiB | H2C | 2,632 | 2,911 (+10.6 %) | 2,677 (+1.7 %) | 26.3 / 25.5 | 19.1 / 16.8 | 4.64 / 4.59 |
| 64 KiB | C2H | 3,496 | 3,547 (+1.5 %) | 3,542 (+1.3 %) | 21.2 / 21.5 | 12.9 / 12.0 | 3.44 / 3.42 |
| 1 MiB | H2C | 2,845 | 3,200 (+12.5 %) | 2,893 (+1.7 %) | 27.0 / 27.2 | 19.9 / 18.6 | 4.46 / 4.42 |
| 1 MiB | C2H | 3,506 | 3,556 (+1.4 %) | 3,556 (+1.4 %) | 22.2 / 22.8 | 15.7 / 15.7 | 3.62 / 3.60 |
| 16 MiB | H2C | 2,860 | 3,200 (+11.9 %) | 2,893 (+1.2 %) | 27.1 / 27.2 | 19.9 / 18.6 | 4.45 / 4.42 |
| 16 MiB | C2H | 3,506 | 3,556 (+1.4 %) | 3,556 (+1.4 %) | 22.4 / 22.8 | 16.0 / 15.7 | 3.61 / 3.60 |

The model columns are INFERRED predictions; residuals compare those predictions with the captured card rates.
The simulation-derived DDR front end reduces the single-direction mismatch to 2.5% across these sizes.
Its read-latency constant was chosen from a card throughput row; that is a stated calibration.
The controller-only model omits the physical PHY and DRAM.

CONFIRMED (saved duplex logs): all 12 records passed, with three repetitions per placement and descriptor combination.

| Descriptor / placement | H2C MB/s | C2H MB/s | Aggregate MB/s over common interval | Active AFI cycles / accepted line | Fast-path / line-port stall |
| --- | ---: | ---: | ---: | ---: | ---: |
| 4 KiB / other bank | 741.8 | 823.4 | 1483.5 | 8.269 | 99.44% |
| 4 KiB / same bank | 740.2 | 824.5 | 1480.3 | 8.280 | 99.42% |
| 1 MiB / other bank | 1039.4 | 1039.4 | 2078.8 | 6.137 | 99.42% |
| 1 MiB / same bank | 831.1 | 831.0 | 1661.9 | 7.670 | 99.62% |

Each direction stops its timer separately.
The aggregate uses twice the bytes divided by the longer elapsed time.
Adding the two directional rates does not give the common-interval aggregate.
UNKNOWN: throughput within only the interval when both channels were busy.
Same-bank and other-bank labels describe starting placement; they do not guarantee continuing stream alignment.
DDR line bits [9:7] select bank, [25:10] select row, and [6:0] select the line within an 8 KiB row.
The bank placements share the same rank and data bus.

CONFIRMED (card counters): H2C line-port/fast-path stalls were 27.053/19.908 cycles per 4 KiB page.
C2H values were 22.379/16.038; active cycles per line were 4.452/3.613.
Differences between counters are not exclusive causal lease measurements; the counters observe different stages.

## Controller findings and model limits

CONFIRMED (controller source): refresh invokes DQS tracking.
INFERRED (controller simulation): refresh plus tracking blocks service for about 130 of every 1,560 AFI cycles.
The existing per-line arbiter changes read/write direction whenever both channels offer work.
INFERRED: DRAM turnaround is the leading duplex bottleneck.
Physical reason counters are still required to confirm that attribution.

| Traffic at the line port | Total | Note |
| --- | --- | --- |
| Arithmetic, 64 B per AFI cycle | 12.8 | CONFIRMED arithmetic |
| One direction, saturated, as built | 10.1 | lease lookup 9 cycles per page, refresh and tracking 8.5 %, bank change 3–4 cycles per 128 lines |
| One direction, lease answer in 1 cycle | 11.0 | the adapter alone still holds 3 cycles per page |
| Both directions, alternating lines, other bank / same bank | 2.4 / 1.0 | read/write turnaround at every line (v1's arbiter) |
| Both, turns of 8 / 32 / 64 / 256 lines, other bank | 7.1 / 9.3 / 9.9 / 9.9 | |
| Both, turns of 8 / 32 / 64 / 256 lines, same bank | 5.4 / 8.6 / 9.6 / 9.9 | |

All performance rows in this table are INFERRED controller-simulation results except the arithmetic peak.
The one-direction ceiling and the duplex ceilings describe different workloads.
The revision-2 model matched 28 initial RTL cases within 2.7% and 16 v1.5 cases within 1.2%.
The controller submodel matched 14 controller-loop cases within 7.6%.
The composed duplex model matched its RTL bench within 3.6%.
Against the card, same-bank 1 MiB duplex remained 18–23% optimistic and unexplained.
That failure remains a limit on v2 predictions.

## Revision-2 architecture

INFERRED design: retain only the thin TLP edge at 250 MHz.
Run the 512-bit engine on the 200 MHz AFI clock and controls at 125 MHz.

| Block | Proposed contract |
| --- | --- |
| RX edge | Registered HIP boundary; parse completions into reserved reorder storage. |
| Tags and reorder | 32 tags, 64 slots of 512 bytes; return a reservation only after its last completion. |
| Completion events | Cross a bounded event FIFO; validate in two stages before releasing tags or slots. |
| In-order drain | Deliver full 64-byte lines through a 16-line FIFO. |
| TX former | Prepare the next header while transmitting; use a registered readyLatency-3 HIP boundary. |
| C2H buffering | 16-line staging, 320-line read window and 512-line TX FIFO. |
| DDR turns | Up to 64 accepted lines/direction; early switch after idle when the peer waits. |
| Lease lookahead | Keep current and next positive page entries; preserve the single memory authority. |
| Descriptors | Separate fetch, issue and retire cursors; reserve CQ capacity before acceptance. |
| Second producer | Ready/valid descriptors with source/context/epoch/job/sequence and a separately reserved completion sink. |

INFERRED revision-2 target: about 5.4 GB/s in each direction for 4 KiB descriptors and 128-byte completions.
The 64-byte-completion variant predicts about 5.1/5.4 GB/s.
One-direction estimates are 6.27/6.35 GB/s for 4 KiB and 6.40/6.40 GB/s for 1 MiB descriptors.
These are conditional model results, not card specifications.
The existing performance bench idles RX on 25% of cycles, independently limiting its H2C rate.
A saturated bench must expose that assumption rather than silently comparing different traffic.

The proposed revision-2 engine could issue younger descriptors before earlier retirement.
A fault therefore needs the first-fault sequence and classification of the accepted suffix.
It cannot promise rollback of younger writes.
The later whole-system design selects a sharper default, described below.

## 2.5 review and later decisions

INFERRED 2.5 proposal: measure reason counters first and batch at the shared DDR convergence point.
It budgets 61–72 M20Ks for buffering and proposes an additive BAR2 extension at 0x800.
The proposed (card figure omitted) each way is a stretch requirement.
Its conservative (card figure omitted) allocation was 2.4+2.4 DMA, 1.024 encoder, 0.256 other clients and 0.320 margin.
The conditional (card figure omitted) predictions require additional measured memory capacity.
FEATURES[11:8] collisions, snapshot coherence and reserved credits need explicit ABI resolution.

The later system design replaces a DMA-local scheduler with one service round for every client.
It replaces sequencer grants with pools and outbox rendezvous.
It replaces long-run credit epochs with per-round quanta.
It retains reason counters, compatibility, storage reservations and v1.5 recovery.
The isolated four-line/eight-idle-cycle arbiter remains a proposed intermediate experiment.
A blind 64-line change is not appropriate for the sparse v1.5 engine.

## Shared DDR round

INFERRED design: one authority owns EMIF, health and ownership.
Every client receives the same slot interface; application logic cannot bypass it.
Each round has a read phase and a write phase, with fixed slot order and configured quanta.
Empty slots are skipped; unused service can go to bulk DMA.
The nominal round limit is 1,024 AFI cycles at 200 MHz.
Refresh and tracking stretch the round and must be counted.

| Round length | Usable capacity (refresh and tracking 8.3 %, two turns per round) | Worst gap a client sees |
|---|---|---|
| 256 AFI cycles, 1.28 us | 11.28 GB/s | 1.93 us |
| 512, 2.56 us | (card figure omitted) | 3.21 us |
| **1024, 5.12 us** | **(card figure omitted)** | **5.77 us** |
| 2048, 10.24 us | (card figure omitted) | 10.89 us |

These are model bounds from controller timing, excluding physical row and bank effects.
The (card figure omitted) planning figure remains until card measurements replace it.
The 1,024-cycle round predicts a 5.77-microsecond gap; the longest physical controller outage remains UNKNOWN.
Default quanta allocate 160 lines to encoder streams, 16 to management/scrub, and about 830 to DMA.
Frame-rate streams can use 32-line FIFOs; accelerated leaf processing needs about 64 lines in the proposal.
Reference stripe fills tolerate longer gaps because they run a superblock row ahead.
All clients stall rather than drop work when service is delayed.

## Capacity and traffic

INFERRED arithmetic: a raw frame occupies 3,110,400 bytes or 48,600 64-byte lines.
A 17-frame reorder buffer needs about 51 MiB.
Eight reconstruction slots need about 24 MiB.
Sequential frame data, pyramids, references, tokens and bitstream belong in DDR.
Random per-superblock tables, stripe caches and context state belong in M20K.

| Traffic, MB per frame | A: no reorder, 1 ref | B/C: 2 refs, unfiltered alt-ref | D: 3 refs, filtered alt-ref |
|---|---:|---:|---:|
| Host frame write (DMA lands it in the lookahead buffer) | 3.11 | 3.11 | 3.11 |
| Pyramid write: 1/2, 1/4, 1/8 luma, made at ingest | 0.68 | 0.68 | 0.68 |
| Lookahead reads: 1/4 luma, current plus 2 neighbours | 0.39 | 0.39 | 0.39 |
| Temporal filter: 7 frames read, 1 written, once per 16 frames | 0 | 0 | 1.56 |
| Source read, encode pass (D codes 17 frames per 16 shown) | 3.11 | 3.11 | 3.30 |
| Reference reads | 3.11 | 6.22 | 9.33 |
| Reconstruction write | 3.11 | 3.11 | 3.11 |
| MV field, statistics, bitstream | 0.30 | 0.30 | 0.30 |
| **Total** | **13.8** | **16.9** | **21.8** |
| **GB/s at 60 fps** | **0.83** | **1.02** | **1.31** |
| Key-frame second (token spill, 4 MB out and back) | 1.31 | 1.50 | 1.79 |
| Share of AFI line slots | 6.5 % | 7.9 % | 10.2 % |

The model assumes cached reference reads, not repeated uncached motion-search traffic.
Five pixels per 40-bit M20K word avoid the waste of storing eight payload bits in a ten-bit word.
The proposed stripe cache falls from about 282 to 225 M20Ks/reference with that packing.
A 40-bit-write/80-bit-read configuration still needs two physical blocks; width names do not override the fit.

## Granules and buffer handoff

INFERRED design: use 1 MiB ownership granules, giving 4,096 entries for 4 GiB.
A 4,096×16 table needs four M20Ks.
Fields are owner[3:0], state[1:0], host read/write permissions and generation[7:0].
States are FREE, OWNED, IN_TRANSIT and RETIRED.
The existing page-health authority writes this table; clients read it.
A failed 4 KiB page retires the whole containing granule.

Three granules hold one frame with 35,328 bytes spare.
That spare space can hold the 32,400-byte eighth-scale luma thumbnail and a small frame record.
A handle contains base[11:0], count[3:0] and generation[7:0].
The generation changes on free; stale handles must fail.
Generation wrap while stale work can remain requires explicit qualification before implementation.

| Transfer | Ownership sequence |
| --- | --- |
| H2C handoff | Allocate from application pool → IN_TRANSIT during DMA → seal → OWNED inbox record. |
| Application release | Drain obligations → increment generation → return to pool. |
| C2H handoff | Application outbox record → IN_TRANSIT during DMA → host completion → increment generation → free. |
| Raw DMA | Retain explicit card address; check granule host_r/host_w permissions. |

Pool descriptors do not name a card address; raw mode remains supported.
The reserved descriptor word at 0x18 becomes a 64-bit user word, such as timestamp or frame number.
Frames land directly in their reorder buffers; ordering changes handles rather than copying frame data.
The proposal treats one 64-byte DDR line as the atomic status-update unit; larger consistency needs another protocol.

| Event | Required proposed behavior |
| --- | --- |
| DMA fault/reset in transit | Keep ownership until drain completes; never deliver a partly filled buffer. |
| Application reset | Stop admissions, drain its accepted memory operations, invalidate handles and flush its queues. |
| Host disappears | Fault/drain DMA; keep application buffers owned and let empty input pools idle. |
| ECC failure | Mark retirement, notify the owner and fail any affected in-transit buffer. |
| Stale handle | Reject and count; issue no memory access. |

## Queue and host lifetime rules

INFERRED later default: prefetch up to 16 descriptors/queue, but issue and retire strictly in order.
Descriptor k+1 cannot modify data before k retires.
Validate at issue so revoked pages are caught after prefetch.
On a fault, discard fetched-only younger entries and preserve v1.5's exact failure boundary.
Overlapped issue would require a negotiated mode and the earlier suffix ledger.
Four queue pairs/direction, switched at 4 KiB boundaries, are proposed to limit bulk head-of-line delay.
A 4 KiB job behind a 16 MiB descriptor otherwise waits roughly 5 ms at (card figure omitted).

A proposed 4 KiB host-memory status page is updated by DMA at 10 Hz and on faults.
A sequence counter detects stale publication; monitoring avoids recurring MMIO reads.
Host mappings remain pinned and direction-correct until completion or proven drain.
Reset acknowledgement must wait for accepted reads, including an offered C2H read, and ordered completion publication.
CONFIRMED (card): the retained reset trial passed 60 rounds and accounted for 7,560 descriptors after the offered-read fix.
Earlier failed reset trials remain part of the v1.5 history.

Acceptance proceeds through counters, batching, shared service, granule comparison, buffer loopback, status page, queues and wide engine.
Each step preserves reset/fault tests and records common-interval rates and service-gap distributions.
The loopback application must return inbox handles through its outbox without AV1-specific behavior.
These remain UNVERIFIED implementation gates.

Local sources: `docs/GOBLINDMA_V2_DESIGN.md`, `docs/GOBLINDMA_V2_DESIGN_REV2.md`, `docs/GOBLINDMA_V2_5_PROPOSAL.md`, and `docs/SYSTEM_DESIGN_2026-11-17.md`.
See [the source register](../evidence/2026-11-17-memory/findings.json) and [retained throughput tables](../evidence/2026-11-17-memory/results.md).
