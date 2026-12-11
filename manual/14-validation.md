# Validation and acceptance

Use the cheapest relevant check first.
Run the portable checks after a source or build-flow change.
Run expensive tests only when their result can affect acceptance.

For documentation in this repository, run:

```sh
make docs-check
```

This check validates links, sentence lengths in the curated pages, licence annotations and restricted content.
It does not program hardware.
It does not prove full ASD-STE100 dictionary compliance.

For implementation work, start with the relevant test in `tests/` and its simulation script in `scripts/`.
Then run `make check`.
The release results are in [VALIDATION.md](../VALIDATION.md).
Icarus and Verilator results must remain separate.
A simulator skip is not a pass.

For an FPGA candidate, require these records:

1. Exact source and generated-input hashes.
2. Tool versions and applied fitter options.
3. All build-stage exit codes.
4. Fitted package pins and resource use.
5. Clock and reset constraints.
6. Setup, hold, recovery, removal, and pulse-width results at required corners.
7. Raw routing bounds for custom data crossings.
8. A separate hardware-test plan and rollback record.

Positive setup slack at one corner is insufficient.
A successful compiler exit is insufficient.
Earlier candidates failed hot setup and were rejected before loading.
The latest combined image passes all 12 build stages and the separate bounded review.
Its worst setup slack is plus 0.043 ns.
Its worst hold slack is plus 0.005 ns.
Recovery, removal, and pulse-width checks pass at all four corners.
All 203 pins, clocks, and required crossing bounds pass review.
All 1,107 recorded inputs and the SOF match their hashes.

These margins are small.
Existing vendor timing-coverage limitations remain.
This is bounded laboratory acceptance, not complete production signoff.
The [combined result](21-combined-result.md) records the hardware trial and its scope.
Later interface and management findings are in the [October 26 register](../evidence/2026-10-26/findings.json).
Publication checks do not rerun their hardware trials.

The original accepted data-path trials are bounded laboratory evidence.
They do not establish full production timing coverage or long-term reliability.
Do not replace their measured results with stronger inferred claims.

Evidence: [combined-build history](../docs/ENGINEERING_2026-10-19_COMBINED_PROFILE.md), [rejected checkpoint](../docs/checkpoints/2026-10-19-physical-options-rejected.json), and [admission source checkpoint](../docs/checkpoints/2026-10-19-reset-admission-source.json).
