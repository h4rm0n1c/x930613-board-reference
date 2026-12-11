# Live unallocated-page read rejection — 2026-10-17

## Result

**CONFIRMED on the installed card:** the PCIe DMA read path rejected a healthy
page beyond the allocator frontier with sticky operation error 4, returned
zero data, cleared the sticky error, and then read back the contents of the
owned page. The host DMA engine completed normally and its mappings drained.
This is one bounded 8-byte rejection and recovery trial, not broad fault or
production-driver qualification.

The successful supervised run used acknowledged allocation result ID 23, then
granted ID 24 to page 24. After page 24, the allocator frontier was 25; the
read-only negative operation selected healthy unallocated page 25. The helper
wrote and read back only 8 bytes on allocated page 24 before the probe. It
issued no write to page 25. It cleared error 4, restored the valid selector to
page 24 for recovery, reread the original payload, and restored the selector to
page 1 during cleanup.

The first attempt (run 001) exposed a helper argument-count guard that rejected
the new mode before VFIO access. No allocation request or DMA was issued in
that attempt. The runner correctly retained VFIO ownership and kept the root
port awake. Recovery used the captured pre-run state to restore BARs, command
`0x0000`, the original empty driver override, unbound endpoint state, and root
power policy `auto`; a fresh ABI read confirmed allocation ID 23 and clear DMA
error state before run 002. The CLI guard and regression test were corrected
before the successful attempt. Both attempts and recovery details are retained
in the external archive below.

## Evidence and bounds

The run-002 log contains the exact helper pass marker:

```text
UNOWNED_READ_REJECT_RECOVERY_PASS allocated_page=24 rejected_page=25 error=4 zero_data=verified recovery_read=verified
```

The before capture reports ABI 0.7 ready, result ID/page 23, two bad pages,
1,048,574 usable pages, a valid idle window on page 1, and no pre-existing DMA
error. The after capture reports result ID/page 24, error valid clear, and the
same healthy/degraded memory state. Its error-code field retains the last code
4 after clear, as expected. The runner confirms BAR/command/driver restoration;
the final host check reads endpoint command `0x0000`, unbound driver, empty
override, and root `auto` policy. The runner's after snapshot is taken while
the root is awake, immediately before restoring `auto`.

The exact helper and source hashes, run logs, before/after captures, and the
failed-attempt recovery note are preserved under
`<archive>`; its
`SHA256SUMS` verifies all archived files.

`SIM_JOBS=8 make check` passed after the helper and workflow changes. Both
Icarus and Verilator pass the composed PCIe/CDC/allocator unowned-page rejection
regression. The physical result does not prove live invalid-window behavior,
runtime-retired-page behavior, DBE handling, repeated error recovery, DMA
throughput, Gen2, or production driver semantics. Those remain separate
acceptance checks.
