# ECC and memory faults

CONFIRMED in Icarus and Verilator: the vendor encoder and decoder pass 21,032 cases in each simulator.
The cases cover single data-bit errors, check-bit errors, and all 2,556 double-bit pairs.
Single data-bit errors are corrected.
Double-bit errors are fatal.
The test does not establish correction of three-bit errors.

A check-bit-only error can assert SBE without the same corrected-data flags as a data-bit error.
Decode the actual status fields.
Do not count only corrected-data indications as all single-bit errors.

The generated controller's ECC injection control is global and sticky.
It is not a page-specific one-shot command.
The vendor control uses SBE bit 2 and DBE bit 3.
Do not expose these raw controls as a production fault API.

A safe future injection interface needs a bounded address, exclusive ownership, precise arming, completion, disarming, and retained evidence.
Its physical register route also needs review.
No live controlled DBE injection is qualified.

At runtime, separate corrected events from fatal events.
Retire a page only with the defined ownership and drain protocol.
Report affected data as lost when correction cannot recover it.
Keep unrelated healthy memory available.
A background scrubber and corrected-error policy remain implementation work.

Memory ECC protects DDR data.
Configuration CRC monitors a different storage system inside the FPGA.
Do not combine their counters or recovery rules.

Evidence: [vendor ECC qualification](../docs/DDR_ECC_FAULT_QUALIFICATION.md) and [configuration CRC](../docs/CONFIGURATION_CRC_MONITOR.md).
