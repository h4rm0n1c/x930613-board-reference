# Multi-page DMA: page-table aperture and host-memory completion

Status (2026-11-13): **Phase A implemented and simulated; not yet built
clean or run on the card.** These pass against the regenerated Qsys fabric:
- the unit, line-fabric and gate simulations;
- the Gen3 roundtrip cosim;
- the host-tool cosim at 4, 64 and 111 pages (111 pages = 444 KiB per
  descriptor), byte-exact;
- a foreign entry, refused at admission with code 9 and no DDR access.

The aperture registers are in BAR2 (gate control block MBOX+0x1C..0x30),
not BAR0. Bursts that cross a 4 KiB slot boundary are supported. Host
IOVAs must stay inside the first 1 MiB HIP window, so the host tool's
`--pages` limit is 111.
Builds on [DDR_LINE_FABRIC.md](https://github.com/h4rm0n1c/goblindma/blob/main/docs/DDR_LINE_FABRIC.md). It also builds on the
2026-11-13 change that makes the admission generation move only on revocation.

## Why

One DMA descriptor moves one 4 KiB page through an MMIO-selected window.
These are card measurements of image `8add452c` (CONFIRMED, with the
single-line DDR path):

| Transfer | Host→DDR | DDR→host |
|---|---|---|
| 64 B | 7.8 µs | 9.4 µs |
| 4 KiB | 14.7 µs | 23.0 µs |

The 64 B time is almost entirely fixed per-descriptor cost. The 4 KiB time
also includes the old single-line DDR path. The line fabric moves 4 KiB in
roughly 0.6 µs in simulation (INFERRED on the card).

So the fixed cost, not the data path, now bounds throughput. Two things
remove it:

- move many pages per descriptor;
- stop paying MMIO reads per completion.

The Intel descriptor length field is 18 bits of dwords, so one descriptor
can move up to 1 MiB − 4 B.

## What we take from the slot-DMA model

The public GPL-2.0 `catapult` Linux driver for Azure hosts (`catapult-shell.h`,
`catapult-drv.h`) describes a slot model with two properties we adopt:

- **Fixed slots, bases programmed once.** Each slot has its own input and
  output buffer, so a submission does not reprogram addresses.
- **Completion in host memory.** Per-slot status words (`full_status`,
  `done_status`, `bytes_received`) live in host RAM, so the host polls RAM
  and the fast path needs zero MMIO reads.

We keep both properties. We keep our own authority model:

- every line is still lease-checked against the memory service;
- revocation still stops traffic.

## Design

### Phase A — page-table aperture (one descriptor, up to 256 pages)

- **Wider local window.** The data movers' local window grows from 12 to 20
  address bits (1 MiB). Each slave address splits into a table index
  `address[19:12]` and a line `address[11:6]`.
  A burst may cross both line and 4 KiB slot boundaries (the burst port
  re-reads the table on a slot change).
- **Aperture table.** A table with 256 entries maps each index to a DDR page
  (20 bits) and holds a per-entry `ok` bit.
  - The host writes entries through BAR0 control registers. These writes are
    posted, so no reads are needed.
  - The host then arms the table.
- **Validation.**
  - Arming starts a validator. It walks the entries through the existing
    `ddr_page_admission_lookup`, one selected page at a time, and records
    each entry's `ok` bit.
  - It also snapshots the admission generation `G` at the start, and
    requires the generation still to equal `G` at the end.
  - At about 30 PCIe cycles per entry, 256 entries take about 30 µs. This is
    paid once per table, not per transfer.
- **Per-line lease.**
  - Each line carries `lease_ok = entry.ok && table_armed`, plus `G`.
  - `ddr_line_fast_path` already rejects any line whose generation is not
    current, so a revocation still stops traffic at once.
  - After a revocation, the table must be re-armed. Only entries whose pages
    are still owned come back `ok`.
- **Busy lock.** The table cannot change while the burst port is busy. This
  extends the existing window lock.
- **Unchanged parts.** The CDC and the fast path are unchanged except for one
  thing: the page comes from the table per line instead of from a single
  window register.
- **Errors.** A line whose entry is not `ok` is rejected with the existing
  code 6 (no lease). The operation gate reports the first error code, as it
  does today.

The expected effect (INFERRED) is about 8 µs of fixed cost plus about 1 MiB
at roughly (card figure omitted), about 175 µs, giving (card figure omitted) per direction for
1 MiB transfers.

### Phase B — completion verdict in host memory

- **The verdict already passes through the gate.** The Intel descriptor
  controller already writes per-descriptor status words to host memory
  (CONFIRMED on the card), and these words pass through
  `dma_native_hip_gate` (`*_status_forward`).
- **Add our gate's result to that word.** The gate puts its own verdict into
  the forwarded word:
  - status;
  - fault source;
  - DDR error code;
  - session generation bits.
- **Effect.** The host reads one host-memory word per transfer and makes
  zero MMIO reads.
- **Kept for diagnostics.** The current MMIO completion mailbox stays.

### Phase C — Microsoft-style slots and several transfers in flight

- **Slots.** A slot is a fixed region of the aperture plus a fixed host
  buffer.
- **Submission.** The host submits a batch of descriptors with one
  last-pointer doorbell. This is the Intel controller's existing table
  mechanism.
- **Gate change.** The gate stops serialising whole operations. It keeps a
  small in-order queue of admitted descriptors. Each descriptor's verdict
  drains in order: the next descriptor's data may flow while the previous
  one completes.
- **Fault attribution.** This needs new rules: a fault is charged to the
  descriptor whose lines carried it. This is the riskiest phase.
- **Order.** It should follow phases A and B, and should be justified by
  measured A/B numbers.

## Verification plan (host-only first)

1. **Aperture table and validator unit testbench.** Cover:
   - every entry `ok`;
   - mixed foreign and unallocated entries;
   - revocation during validation;
   - revocation after arming;
   - re-arm;
   - writes to the table while busy, which are rejected.
2. **Line-fabric service testbench, extended to multi-page.** Stream a
   256-page aperture, including one foreign entry, while a retirement barrier
   runs.
3. **Gen3 cosims.** The roundtrip and host-tool cosims at 64 KiB and 1 MiB
   transfers, byte-exact, against the real generated Qsys fabric.
4. **Quartus build.** Placement review, and the line-fabric clock-crossing
   check.
5. **Card bench, with user approval.** 4 KiB, 64 KiB and 1 MiB in each
   direction.

## Open questions

- **Table residency.** 256 entries × 21 bits fits one M20K; the read latency
  adds one pipeline stage in the burst port.
- **Host table writes.** Should the host write entries one MMIO write each
  (about 256 writes per table, once), or should the card fetch a page list
  from host memory? Writing entries is simpler and is one-time; fetching
  saves host MMIO for very frequent re-arming. Start with MMIO.
- **Bounds.** A descriptor that crosses the end of the armed range must be
  rejected at admission, not mid-transfer.
