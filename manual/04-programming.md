# Programming and recovery

The onboard FT232H supports the working MPSSE JTAG cable path.
The preserved cable source is `tow3rs/jtag-mpsse-blaster`.
The exact source revision is in [sources](16-sources.md).
A source revision alone does not identify an installed binary.

Volatile JTAG programming is CONFIRMED on this card.
Visible LED changes and PCIe data transfers followed reviewed SRAM loads.
The original flash was not replaced during these tests.

Use this sequence for a new candidate:

1. Create a fresh build directory.
2. Record source hashes, tool versions, options, and constraints.
3. Generate IP and verify the actual generated interface widths.
4. Inspect synthesis warnings and inferred storage.
5. Review fitted pins, clocks, reset paths, and timing.
6. Reject the image if any required acceptance check fails.
7. Prepare a finite test and an identified recovery image.
8. Review host ownership before the separate JTAG load.
9. Record the loaded SOF hash and observed ABI.
10. Record the outcome before another load.

Do not infer success from the assembler exit code.
Do not associate an old SOF with the current source tree.

The known ABI 0.7 rollback image has this SHA256:

```text
8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477
```

The file is in local evidence storage, not this repository.
Its availability and host recovery conditions must be checked before a test.

CONFIRMED on this card: a volatile reload can zero endpoint BAR registers while Linux retains old assignments.
Do not access a BAR until configuration and Linux resources agree.
A scoped removal and rescan restored assignments in the measured recovery.
The guarded recovery helper accepts only an unbound endpoint with BME off and one downstream function.
Its expected BAR0 is 4 KiB; BAR2 is 32 KiB.
It is not a general recovery procedure for every image.

Use these additional recovery checks:

1. Save current driver ownership, events, root policy, and link control.
2. Establish certain DMA cleanup before removing ownership.
3. Verify the current FPGA root has no unrelated downstream functions.
4. Verify the recovery SOF hash and JTAG identity.
5. Review the volatile load separately.
6. Restore saved link control before a scoped rescan.
7. Reconcile BAR assignments before MMIO.
8. Wait for fresh DDR qualification and reject old allocations.
9. Retain startup events before restoring the required driver mode.
10. Verify driver state, root policy, and unrelated host services.

Do not copy a root-port control constant from another trial.
Polling-only and MSI-bound restoration are different targets.
MSI enables bus mastering, so DMA must be verified idle before that transition.
The measured recovery preserved the RAID controller and EEPROM driver ownership.
See [image applicability](22-images.md) and the [October 26 evidence register](../evidence/2026-10-26/findings.json).

After a reload, reject old allocations and request identifiers.
If DMA completion is uncertain, preserve mappings and ownership.
A reset or reload is not a safe substitute for demonstrated drain.

Evidence: [validation history](../VALIDATION.md) and the [October 26 register](../evidence/2026-10-26/findings.json).
