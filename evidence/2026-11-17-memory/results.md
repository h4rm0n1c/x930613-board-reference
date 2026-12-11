# Memory and DMA results

CONFIRMED labels apply only to captured card rows. Model columns and proposed budgets remain INFERRED.

| Descriptor / placement | H2C MB/s | C2H MB/s | Aggregate MB/s over common interval | Active AFI cycles / accepted line | Fast-path / line-port stall |
| --- | ---: | ---: | ---: | ---: | ---: |
| 4 KiB / other bank | 741.8 | 823.4 | 1483.5 | 8.269 | 99.44% |
| 4 KiB / same bank | 740.2 | 824.5 | 1480.3 | 8.280 | 99.42% |
| 1 MiB / other bank | 1039.4 | 1039.4 | 2078.8 | 6.137 | 99.42% |
| 1 MiB / same bank | 831.1 | 831.0 | 1661.9 | 7.670 | 99.62% |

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

| Traffic at the line port | Total | Note |
| --- | --- | --- |
| Arithmetic, 64 B per AFI cycle | 12.8 | CONFIRMED arithmetic |
| One direction, saturated, as built | 10.1 | lease lookup 9 cycles per page, refresh and tracking 8.5 %, bank change 3–4 cycles per 128 lines |
| One direction, lease answer in 1 cycle | 11.0 | the adapter alone still holds 3 cycles per page |
| Both directions, alternating lines, other bank / same bank | 2.4 / 1.0 | read/write turnaround at every line (v1's arbiter) |
| Both, turns of 8 / 32 / 64 / 256 lines, other bank | 7.1 / 9.3 / 9.9 / 9.9 | |
| Both, turns of 8 / 32 / 64 / 256 lines, same bank | 5.4 / 8.6 / 9.6 / 9.9 | |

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

| Round length | Usable capacity (refresh and tracking 8.3 %, two turns per round) | Worst gap a client sees |
|---|---|---|
| 256 AFI cycles, 1.28 us | 11.28 GB/s | 1.93 us |
| 512, 2.56 us | (card figure omitted) | 3.21 us |
| **1024, 5.12 us** | **(card figure omitted)** | **5.77 us** |
| 2048, 10.24 us | (card figure omitted) | 10.89 us |

Source paths and source hashes: findings.json. Same-bank model discrepancy and separate directional timers limit interpretation.
