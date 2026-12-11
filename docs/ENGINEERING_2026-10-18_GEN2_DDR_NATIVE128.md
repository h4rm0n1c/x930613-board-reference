# Gen2 x1 composite DDR payload qualification, native 128-bit DMA

## Result and scope

**CONFIRMED on this card on 2026-10-18:** the ABI 0.8 composite passed a
64-byte host/DDR round trip, eight-page isolation with deferred rereads, and
128 full-page integrity iterations with a final-content reread. Both root
and endpoint reported Gen2 x1 on the lane-0 riser. Each payload workflow
proved DMA drain/reset, PCIe Transactions Pending clear, mapping release,
endpoint unbind and restoration of command zero. These are bounded integrity
results, not throughput, production-driver or long-duration qualification.

The exact fitted SOF is unchanged from the earlier failed host-profile trial:
`e394a83f2beeed6e6b5a6b514fa99ea86b8f5b0d39b7912370f89df8327c871e`.
The corrected helper SHA256 is
`82366219c4f43d30a28277700deb6ef37a0703394a9a01403848ffd3d5f09052`.
It is built with `DMA_BEAT_BYTES=16`, selects quadword mode (control bit 11),
and limits each chunk to 127 native beats, or 2032 bytes.

The failed-trial and recovery record (internal record, not published)
explains why the previous 64-bit host profile stalled and how separately
reviewed root-link containment recovered it without a host reboot. The
corrected trial required no new Quartus compile and no FPGA source change.

## Physical measurements

| Trial | Allocation/page | Payload and pattern | Completed DMA chunks |
| --- | --- | --- | --- |
| Initial round trip | ID 1 / page 1 | 64 bytes, xorshift32 seed `0x617a` | 3 |
| Eight-page isolation | IDs 2–9 / pages 2–9 | 4096 bytes each, distinct xorshift32 seeds beginning `0x930613`; all pages reread after all writes | 72 |
| Integrity loop | ID 10 / page 10 | 128 full-page write/read iterations, seeds beginning `0x20261017`, plus final reread | 771 |

All 846 chunks reported done/length status `0x11`; payload, untouched-tail,
host guard and operation-error checks passed. Each workflow emitted
`ROUNDTRIP_CLEANUP_COMPLETE`; the larger tests also emitted
`MULTIPAGE_ISOLATION_PASS` and `SUSTAINED_INTEGRITY_PASS`. The startup map for
this candidate session reported two bad pages and 1,048,574 usable 4-KiB pages.
These are this start's measurements, not a universal fixed bad-page count.

QSFP PCS/PMA resets remained asserted throughout. No QSFP snapshot, cage
sideband drive, flash or EEPROM operation occurred. The test establishes no
physical QSFP routing, CSR or link result.

## Source, generated IP and validation

Evidence is archived at
`<archive>`:

- `load-review.json` carries the separate exact-image review and unchanged
  timing/coverage restrictions from the prior fit. Raw response routing still
  misses the extra 6-ns margin goal; production signoff remains open.
- `hardware-provenance-check.json` confirms no authoritative hardware input
  changed from the fitted-image checkpoint. `source-inputs.tar.gz` records the
  later host-source snapshot; it must not be called the original SOF source
  revision. Test/doc changes after preparation are recorded separately.
- `make-check.log`: full `SIM_JOBS=8 make check` passed. Both C profiles compile
  with warnings as errors; ten harness admission/transfer tests and eighteen
  workflow tests pass, plus the repository's paired RTL simulations.
- `generated-dma-width-simulation/`: Icarus and Verilator use the exact
  generated 128-bit module, hash-matched to the fitted archive. Old 64-bit mode
  reproduces 32-of-64-byte writes and busy status `0x2`; native mode completes
  16-, 64- and 2032-byte requests. This is vendor-core simulation, not PCIe/PHY
  simulation. The old negative case is expected to stall.
- Per-workflow directories preserve captures, admission metadata, helper logs
  and cleanup records; the outer transcript and result record preserve link
  checks and known-image restoration.

ABI 0.8 alone does not identify the DMA master width. The current explicit
profile is selected using generated-image evidence; exposing native width and
burst limits as a verified hardware capability remains a production requirement.
The diagnostic 1-MiB host aperture, lack of allocation free/session generation,
interrupt/queue support and general reset/removal recovery also remain open.

## Final restoration

**CONFIRMED:** the outer trial restored the exact ABI 0.7 recovery SOF, Gen1
x1 and a fresh allocation session. Startup qualified 1,048,573 usable pages and
3 bad pages on this final start. Endpoint command is zero and driver unbound;
root power policy is `auto`. Adaptec remained bound and the checkpoint filesystem
mounted. The complete trial exited zero with `candidate_pass`, `restored` and
`dma_cleanup_certain` all true. No reboot or persistent programming was needed.
