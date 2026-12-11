# Scope and evidence

This manual covers Microsoft X930613-001, Catapult v2, also called Storey Peak.
It records one development card and the sources used to develop that card.
The reference author reports shared FPGA pinouts for Pikes Peak and Storey Peak.
External connector differences and board revisions still require comparison.
Do not apply this manual to another board without a comparison.

The target is reusable support for the complete card.
The target includes PCIe, DDR3 ECC, QSFP, telemetry, clocks, reset, indicators, boot, settings, diagnostics, and Linux tools.
Each application must use common board services.
A new requirement adds to this target.
It does not remove an existing requirement.

The target is incomplete.
The combined image has passed bounded timing review and a hardware trial.
Simultaneous traffic, production driver behavior, and fault recovery remain open.

Use these evidence labels:

| Label | Meaning |
| --- | --- |
| CONFIRMED | A specified measurement, captured record, source inspection, or test establishes the stated result. |
| COMMUNITY-CONFIRMED | A public project or report establishes a result on another card or in its source. |
| INFERRED | Available facts suggest the result. A direct check is absent. |
| UNVERIFIED | A proposed result or implementation needs the specified test. |
| UNKNOWN | Available evidence does not establish the answer. |

Always include the evidence context after CONFIRMED.
A simulation result is not a card measurement.
A successful fit is not a card measurement.
An image hash does not establish its source revision.

Use card measurements first, then captured logs, recovered board evidence, vendor documentation, community documentation, and inference.
Keep failed tests and superseded findings.
Use the dated record to resolve a conflict.

The manual is the curated entry point.
The implementation documents preserve engineering history.
Their early statements can be obsolete.
Consult [the evidence register](../evidence/claims.json) and [remaining work](15-open-work.md) before a new test.
Selected card findings include evidence through November 16.
Implementation snapshots retain their original dates and bytes.

Selected offline design and characterization records extend through November 17.
These records do not change the dates or scope of card measurements.
