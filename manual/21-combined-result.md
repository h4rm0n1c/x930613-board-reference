# Combined timing and hardware result

CONFIRMED by compile and card measurements on 2026-10-19.
The combined image passes bounded timing review and alternating packet, DDR, and temperature tests.

The exact SOF SHA256 is:

```text
4b42e9d9224a922fe0d448648a0ddc92c41387a2af3406db75e26d10ca0c96e5
```

| Check | Result |
| --- | --- |
| Build stages | All 12 stages exit zero. |
| Setup, slow hot | Plus 0.043 ns |
| Setup, slow cold | Plus 0.263 ns |
| Setup, fast hot | Plus 0.272 ns |
| Setup, fast cold | Plus 0.354 ns |
| Minimum hold | Plus 0.005 ns |
| Recovery, removal, pulse width | Positive at all four corners; required TNS zero |
| Source and image hashes | All 1,107 inputs and the SOF match. |
| Package pins | All 203 pins match. |
| DDR request raw delay | 8.069 ns against the 12-ns review bound |
| DDR response raw delay | 7.093 ns against the 8-ns review bound |
| Packet clock | Exact 8/33 ratio; ADC clock remains separate |
| Host link | Gen2 x1 through the lane-0 riser |
| Packet workload | Eight batches, 1,024 correct frames, no retained or new errors |
| DDR workload | 64-byte roundtrip, eight isolated 4-KiB pages, 128 full-page integrity iterations |
| Temperature | Valid 31 to 34 degrees Celsius |
| Cleanup | DMA mappings released; command zero; baseline restored READY |
| Host coexistence | Adaptec binding and RAID mount remain intact; root policy returns to auto |
| Final portable checks | Full host suite exits zero after 493 seconds. |

The queue change removes live command validation from combinational backpressure.
Local registered admission, occupancy, and fault state control readiness.
Malformed commands latch a fault without memory issue or false completion.
Previously queued valid work can drain.
The regression covers both native DMA widths.

The first physical trial stopped before DMA.
Its generic control reader rejected the combined image's 16-KiB BAR.
The procedure restored the baseline.
The reader fix validates ABI 0.10 and 0.11 spans before a bounded remap.
It rechecks the header and restores the original PCI command.
The retry uses the same SOF and passes.
The failed attempt remains in the evidence records.

The candidate startup excludes three memory pages.
The final baseline startup excludes two pages.
These counts describe separate startup scans, not permanent universal maps.

The tested packet and DMA operations alternate.
They do not run simultaneously.
The current DMA workflow requires the packet transmitter and test session to be stopped.
The next workload milestone needs one coordinated host owner before concurrent testing.
Do not remove that guard to simulate concurrency support.

Timing margins are small.
The inherited vendor timing-coverage limitations remain.
The result does not establish production timing signoff, sustained throughput, runtime retirement, or general PCIe recovery.

A private source manifest identifies the latest development tree.
It includes the later host-only reader fix.
The [frozen FPGA source record](../evidence/combined-2026-10-19/source-snapshot.json) identifies the actual build input snapshot.
Do not call these two snapshots identical.

Evidence: [fit checkpoint](../docs/checkpoints/2026-10-19-registered-ready-fit.json), [hardware checkpoint](../docs/checkpoints/2026-10-19-combined-ready-hardware.json), and [hardware result](../evidence/combined-2026-10-19/hardware-trial-result.json).
