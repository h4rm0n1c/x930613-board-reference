# Gen3 native DMA host tool

`scripts/gen3-dma-roundtrip.c` moves one 4 KiB page host → owned DDR page → host
through the Gen3 platform image built with `CATAPULT_PCIE_GEN=3 CATAPULT_DDR_DMA_TARGET=1`
(stage 2, SOF `66e7790a…`, checkpoint `20261112-20261112-gen3-native-dma`).
It uses Intel's external descriptor controller at BAR2 (read mover 0x000, write mover 0x100)
and the Catapult completion mailbox at BAR2 0x200. Page ownership comes from the BAR0 allocator.

## Status (2026-11-12)

| Check | Result |
| --- | --- |
| `--selftest` (descriptor encoding, index policy, completion classification, dead-endpoint guard) | PASS, in `make check` |
| Tool-in-the-loop co-simulation, pattern `OOUO`, fabric `build/native-gen3-ddr-subsystem.tFJdwa` | PASS: 3 round trips + 1 unowned rejection, 3072 DDR beats, no IOVA violations |
| Card, image `66e7790a…` (2026-11-12) | Live VFIO path and first BAR2 MMIO CONFIRMED (`DMA1`); tool refused because the gate never left reset quarantine (image defect, see below). No DMA attempted |
| Card, image `f9e39e39…` (seed 5, 2026-11-12) | **CONFIRMED at Gen3 x8.** Owned round trips PASS: four completions DONE, returned page == source, guard intact. Unowned rejection PASS (error 9). An owned transfer still works after the rejection. The controllers continued across six processes. Evidence: `<archive>` |
| Co-simulation, pattern `OBO` (benchmark mode), fabric `ksFmtV` | PASS: 64, 256 and 4096 byte transfers carry the right data and leave the rest of the page untouched; the round trip after the benchmark continues at the right descriptor slot |
| Card throughput, image `f9e39e39…` (2026-11-12) | **CONFIRMED.** `--bench`, 4 sizes x 20 transfers each way, all data correct, status words 80/80 both directions, no kernel messages, BME off afterwards. See "Throughput" below. Evidence: `<archive>` |
| Line DDR path, image `058bd07c…` (seed 5, 2026-11-12) | Built, verdict PASS (setup +0.026, hold +0.010 ns), placement review PASS. Simulation: 4 KiB in 1803 write and 2468 read PCIe cycles, against about 13,800 and 27,600 for the beat bridge. Not yet on the card |
| Multi-page aperture (Phase A, 2026-11-13), fabric `build/native-gen3-ddr-subsystem.oFRZ6V` | Co-simulation PASS: `OOUO` unchanged; `OMFPO` at 4 pages (legacy before and after multi-page); `MF` at 64 pages (256 KiB per descriptor byte-exact both ways, 8192 DDR lines; a foreign entry gives ok=63 and is refused with error 9, no DDR access); `M` at 111 pages (444 KiB). Not yet built clean or run on the card |
| Card throughput, line image `8add452c…` (seed 2, 2026-11-12) | **CONFIRMED.** `--bench`, 4 sizes x 20 each way, all data correct, status words 80/80, no new kernel messages. 4 KiB host→DDR (card figure omitted), DDR→host (card figure omitted) (4.3x and 5.2x the beat bridge). See "Line path throughput" below. Evidence: `<archive>` |

**Card finding (2026-11-12):** `dma_operation_gate` resets into QUARANTINE and leaves only when
`recovery_quiesced` is high. The top level ties that input to 0, but every simulation tied it to 1,
so on the card the window stayed busy and no DMA could be admitted.
- Fix: `dma_native_hip_gate.sv` leaves the power-up quarantine once. A later fault quarantine
  still holds until reset.
- The gate, fabric and co-simulation tests now tie `recovery_quiesced` to 0, as the hardware does.
- Evidence: `<archive>`.

The co-simulation runs the tool's own C session code. The testbench
`tests/gen3_dma_host_cosim_tb.sv` passes its BAR2 accesses to the generated fabric and
serves every device read and write from the tool's host pages, with per-IOVA permissions.
BAR0 and config space come from a small platform model in the tool.

## Protocol facts established in co-simulation

- Each direction produces two gated completions, and each needs an ack:
  - the descriptor fetch, with ID `0x80|n` for reads or `0xC0|n` for writes;
  - the payload, with ID = descriptor index.
- With descriptor ID = index N, programming the last pointer = N works with fresh
  controllers (N = 0 after reset). It also works with retained controllers across processes:
  - N = last + 1;
  - no table or FIFO rewrite, since writing FIFO lo would reload the table address.
- On an unowned page, both fetch completions report FAILED / fault DDR / error 9, and the
  DDR is never accessed. The next owned session still works at index N + 1, so the
  controllers stay in step.
- Controller status words: on the card **both** controllers write `1` to table + 4·ID through the HIP
  Txs port (CONFIRMED, 2026-11-12). The Qsys listing shows RdDCM as terminated, so the read
  controller's write must take another route; that route is **UNKNOWN**.
  - The extracted simulation fabric ties Txs off, so simulation shows neither word.
  - The tool reports both words but requires neither; the gate mailbox completion is authoritative.
  - Each table may hold only 0 or 1 in its own ID slot. Any other table change fails the run.

## Safety rules the tool enforces

- Every BAR access is one aligned 32-bit load or store.
- An all-ones read or config read stops all device access. The tool returns DEAD_ENDPOINT
  with no restore writes. Isolate the endpoint from outside: Link Disable, then remove;
  never run `lspci -vvv`.
- Preflight checks:
  - identity 1172:0001, class ff0000, LnkSta Gen3;
  - memory decode on, BME off, no Transactions Pending;
  - BAR0 ABI 0.7/0.8, healthy, DDR capability present, no Gen2 DMA1 profile;
  - window service present, mailbox `DMA1` idle, controllers in step.
- Bus mastering is enabled only after the page is allocated and the window selected, then
  turned off and verified before IOVAs are unmapped.
- No completion after an accepted descriptor is UNCERTAIN. The process keeps its mappings
  and blocks (fail-stop) until the image is reloaded with the endpoint isolated.
- It refuses to continue when the descriptor index would exceed 126 (table wrap).
  Reload the image to reset.
- No flash, EEPROM or I2C access.

## Commands

```sh
make gen3-dma-tool                       # compile + self-test (host only)
build/gen3-dma-roundtrip --inspect 0000:02:00.0 <group>   # read-only register snapshot
GEN3_DMA_SYNTHESIS=build/native-gen3-ddr-subsystem.tFJdwa/generated/synthesis \
  python3 scripts/catapult-status.py run gen3-dma-host-cosim --heavy -- \
  scripts/sim-gen3-dma-host-tool.sh      # co-simulation (~6 min); GEN3_DMA_COSIM_PATTERN=OOUO
```

Live run (only with explicit approval): load the image, then bind 0000:02:00.0 to
vfio-pci alone in its IOMMU group. Read the allocator's last result ID (BAR0 0x34c,
0 after load), then run:

```sh
make gen3-dma-roundtrip-check ARGS="0000:02:00.0 <group> 0"
make gen3-dma-roundtrip-check ARGS="0000:02:00.0 <group> 1 --unowned-check"
```

The third argument is the allocation ID that the previous run printed (`allocation_id=`).

Each invocation consumes one allocator page and one descriptor index until the next image load.

### Multi-page aperture (`--pages N`, needs a Phase A image)

`--pages N` (1..111, for `--live` and `--bench`) allocates N pages (allocation IDs
advance by N), writes them to the gate's aperture table and arms it. It then moves
N x 4 KiB per descriptor each way and disarms the table at the end. `--pages 1` is the
legacy single-window path. With `--unowned-check`, the last entry is replaced by an
unallocated page; the table arms with ok = N-1 and the gate refuses the descriptor
(error 9) before any data moves. `--bench --pages N` defaults to sizes 4096 and N x 4096.

Host layout for N > 1: N source pages from IOVA 0x20000, then N destination pages,
then one guard page; the descriptor tables keep 0x13000 and 0x14000. All IOVAs stay
in the first 1 MiB HIP address-translation window, which bounds N at 111.

Aperture registers (BAR2, gate control block at 0x200; one aligned 32-bit access each):

| Offset | Name | Access |
| --- | --- | --- |
| 0x21c | CAPS | R: 0x0100_0001 (aperture present, 256 slots) |
| 0x220 | AP_INDEX | RW: next entry index |
| 0x224 | AP_ENTRY | W: page[19:0] at AP_INDEX, then AP_INDEX+1 (refused while busy or validating) |
| 0x228 | AP_COUNT | W: count[8:0] used at the next arm; R: armed count |
| 0x22c | AP_COMMAND | W: bit0 arm, bit1 disarm, bit2 clear refused |
| 0x230 | AP_STATUS | R: bit0 armed, 1 table_valid, 2 validating, 3 revoked, 4 failed, 5 refused, 6 legacy; [24:16] ok_count |

A revocation (retirement, barrier, map change) ends the table (revoked = 1); the host
re-arms, and only still-owned entries return ok. Writing the BAR0 window (0x334) puts
the table back into legacy single-page mode on the next window change.

Co-simulation letters (`GEN3_DMA_COSIM_PATTERN`): O owned, U unowned, B bench (one
page); M owned, F one foreign entry, P bench, all at `GEN3_DMA_COSIM_PAGES` pages
(default 4).

Never run `--live` inside a polling loop: each `--live` run is a full session that consumes an
allocation and a descriptor index. Poll with `--inspect` instead.

## Throughput (card, 2026-11-12, CONFIRMED)

`--bench` runs one owned page and, per size, N round trips. Each time is host
`CLOCK_MONOTONIC` from the last-pointer write to the spin-polled mailbox completion. It
includes the fetch acknowledge and up to one MMIO read of polling granularity (about 1 µs).
Medians of 20 transfers:

| Size | host→DDR (read mover) | DDR→host (write mover) |
| --- | --- | --- |
| 64 B | 7.75 µs ((card figure omitted)) | 9.43 µs ((card figure omitted)) |
| 256 B | 10.83 µs ((card figure omitted)) | 14.81 µs ((card figure omitted)) |
| 1 KiB | 21.51 µs ((card figure omitted)) | 35.90 µs ((card figure omitted)) |
| 4 KiB | 63.00 µs ((card figure omitted)) | 119.01 µs ((card figure omitted)) |

- Descriptor fetch to fetch completion: 2.44 µs in every case.
- Slope from 1 KiB to 4 KiB (INFERRED from these numbers):
  - host→DDR: about 108 ns per 64-bit beat, about 27 cycles at 250 MHz, (card figure omitted);
  - DDR→host: about 216 ns per beat, about 54 cycles, (card figure omitted).
- The limit is the DDR side, not PCIe. Gen3 x8 carries about 7 GB/s. `ddr_dma_avalon_target`
  is a no-burst, single-beat bridge: each 8-byte beat makes one full crossing to the DDR
  clock domain and back before the next is accepted. DDR reads (the DDR→host direction) take
  about twice as long as writes.
- For scale: raw 1080p60 4:2:0 8-bit video is about 187 MB/s. A useful AV1 data path needs a
  burst-capable, pipelined DDR path. The per-transfer cap is also one 4 KiB window page.

## Line path throughput (card, 2026-11-12, CONFIRMED)

Image `8add452c…`, same tool binary as above, defaults (64, 256, 1024, 4096 bytes x 20).

| Size | host→DDR median | DDR→host median | Round trip |
| --- | --- | --- | --- |
| 64 B | 7.75 µs ((card figure omitted)) | 8.10 µs ((card figure omitted)) | 21.3 µs |
| 256 B | 7.75 µs ((card figure omitted)) | 8.87 µs ((card figure omitted)) | 22.1 µs |
| 1 KiB | 9.29 µs ((card figure omitted)) | 12.08 µs ((card figure omitted)) | 26.8 µs |
| 4 KiB | 14.74 µs ((card figure omitted)) | 22.98 µs ((card figure omitted)) | 43.1 µs |

- Slope from 1 KiB to 4 KiB (INFERRED): host→DDR about 113 ns per 64-byte line (about 28 cycles,
  matching the simulated 1803 cycles per 4 KiB); DDR→host about 227 ns per line (about 57 cycles;
  simulation with a 20-cycle DDR model gave 39).
- About 7 µs per transfer is fixed cost: the descriptor fetch (2.4 µs) and status handling.
- Next limits: one outstanding line per clock crossing, and one 4 KiB page per transfer.
  Several outstanding lines (reads especially) and multi-page transfers are the next steps.

```sh
build/gen3-dma-roundtrip --bench 0000:02:00.0 <group> <prev_id> [--sizes 64,256,1024,4096] [--iterations 20]
```

A run uses sizes × iterations descriptor slots out of 127 per image load. The tool refuses to
start if they do not fit.

### Image fixes that card bring-up required (2026-11-12)

1. Gate power-up quarantine exit (above).
2. `ddr_dma_avalon_bridge.sv` now captures pending requests in any IDLE cycle. This removed the
   ownership compare from 104 register enables (setup −0.148 ns before the change). The bridge
   testbench passes in Icarus and Verilator.
3. `pcie1_inventory_top.sv`: the 80-bit DDR status synchronizer is forced into flops
   (`preserve`, synchronizer identification, no auto shift-register). Quartus had inferred it as
   `altshift_taps` RAM.

After those fixes:

| Seed | Result |
| --- | --- |
| 4 | −0.442 ns |
| 1 | −0.633 ns |
| 5 | pass (+0.003 ns) |

The remaining failures were spread across Intel HIP FIFO paths. The 250-MHz margin is thin.
