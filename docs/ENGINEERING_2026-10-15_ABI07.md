# ABI 0.7 controlled engineering pass

Historical review state; the subsequent [2026-10-16 record](ENGINEERING_2026-10-16_DDR_ROUNDTRIP.md)
classifies the lab-load limits and records the first physical DDR round trip.

## Scope and review

The next acceptance result remains one healthy, allocator-owned page passing a
physical host-to-DDR-to-host transfer. Three bounded Luna tasks covered timing
evidence, the host harness and QSFP register applicability. The primary agent
reviewed their changes and retained control of build and hardware decisions.
Historical USB, RAID and SSH chores did not become implementation tasks.

## Maintained build inputs

The prior disposable Avalon-MM bridge experiment is now represented by
`PLATFORM_CONTROL_PIPELINE=1` in the Qsys generator. The composite build enables
it by default through `CATAPULT_CONTROL_PIPELINE=1`; both can be explicitly
disabled for controlled comparison. The bridge registers commands and responses
on the 64-bit PCIe control boundary. DMA address routes and BAR mappings are
preserved. Offline generation covers both bridge choices and both DDR-target
choices, plus invalid/duplicate bridge refusal without overwriting the input.

The source-as-found event queue already decouples event-record acceptance from
host pop acceptance. The old -0.038 ns report describes an earlier netlist;
it does not justify another speculative event-path edit. The earlier debug-port
generation mismatch likewise came from a partially patched generated hierarchy.
The maintained regeneration flow restores the vendor wrapper and reapplies the
existing complete diagnostic patch. Fresh synthesis reached Fitter.

The optional no-DDR topology has on-chip memory at the same card-local address
used by the DDR target. ABI number and successful data copying would therefore
permit a false physical-DDR claim. A read-only target-presence bit at BAR0
`0x338[3]` now comes from the same generator flag that chooses the actual DDR
target. Missing-target builds reject window configuration and report absence.
The host harness requires the bit; it is experimental ABI 0.7, with earlier
unadvertised variants deliberately ineligible for this test.

## Host harness and ABI readers

`scripts/pcie-ddr-roundtrip.c` and its Python wrapper implement the dedicated
64-byte VFIO/IOMMU lab check. [DDR_ROUNDTRIP](DDR_ROUNDTRIP.md) records admission,
allocation sequence IDs, permissions, data/guard checks, cancellation, cleanup
and the limits of process-retention quarantine. The tool does not bind drivers
or program images. It supports degraded-but-ready DDR and a reset-invalid
window; it does not probe an arbitrary default page.

Review corrections included clearing stock DMA GO before reloading LENGTH,
using the production transfer routine in the fake-register test, checking PCI
class and BAR flags/address consistency, marking possible DMA before GO,
requiring Transactions Pending to clear before unmapping, and printing PASS
only after restoration and mapping release. The invalid selector cannot be
restored because this ABI has no disable operation; the owned page remains
selected and allocated, explicitly reported. MMIO hangs and live VFIO failure
paths remain unverified. A second read-only review found no additional concrete
unsafe sequence or false-PASS path.

Both guarded PCIe readers now accept experimental ABI 0.7, retain refusal of
unknown versions, and have fixtures for restored PCI command/selector state.
The control decoder reports DDR-target presence separately from window validity.

## Independent QSFP result

The current shared-controller dual-PHY variation uses a 125 MHz status clock,
`HAS_MAC=0`, `HAS_PHY=1` and `ENA_KR4=0`. The installed KR4 example is not a map
guarantee for this variation. [QSFP_STATUS_MAP](QSFP_STATUS_MAP.md) records the
vendor table evidence and its availability limits. The capture now reads five
PCS candidates (`0x013`–`0x017`) only, excludes CAUI-4-only `0x010` and MAC
counter `0x22a/b`, and describes consuming read effects. Reset, start and timeout
clear stale data; the upper 96 output bits stay zero. Both simulators check
exact addresses, no autonomous reads, timeout/reset behavior and reserved zeros.
This module remains unintegrated and makes no physical link claim.

## Validation and provenance

`make check` passed after all code changes on 2026-10-15; log
`build/abi07-orchestrated-make-check.log`. This includes paired simulation,
host-reader fixtures, three Qsys-generator tests and six offline harness tests.
The C helper compiles in normal and test configurations with
`-std=c11 -Wall -Wextra -Werror -O2`. The test-only entry point is excluded from
the live binary. `git diff --check` passed. No card access or programming was
performed by this engineering pass.

Builds use isolated RAID worktrees to preserve root filesystem headroom:

- `abi07-pipeline-20261015a` was deliberately stopped during synthesis when the
  missing target-presence safeguard was found. It is not a completed candidate.
- `<archive>` freezes the corrected
  inputs before generation. `build/source-before.json` lists source hashes,
  base commit `2aa2182020a05c541d0a5fdea35e57f7fb21e607`, command and environment;
  `source-inputs.tar.gz` preserves the full source snapshot. The flow writes a
  matching completion manifest and checks the frozen inputs after it ends.

The final working tree also contains subsequent host tests/docs and independent
QSFP changes. It must not be described as byte-identical to the build snapshot.
All 71 non-QSFP hardware source files matched that snapshot at review; the
generated Qsys and RTL explicitly contain `DDR_DMA_SERVICE_PRESENT=1` and the
control pipeline. The composite QSF contains no QSFP snapshot source.

## Completed fresh build

The full Quartus 25.1std build completed at 00:00:32 +0800 on 2026-10-16, with
exit 0, 0 errors and 302 total warnings. The source manifest comparison passed.
Synthesis, fit, assembly and timing belong to the same fresh directory
`build/catapult-diag.eM5hpE/`. SOF SHA256:
`8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477`.
The fit uses 19,317 ALMs, 30,346 registers and 3,491,960 block-memory bits.

Reported minima in ns (excluding the separately generated detailed DDR reports):

| Model | Setup | Hold | Recovery | Removal | Pulse width |
| --- | ---: | ---: | ---: | ---: | ---: |
| Slow 900 mV, 85 C | 0.033 | 0.100 | 0.633 | 0.153 | 0.263 |
| Slow 900 mV, 0 C | 0.291 | 0.076 | 0.917 | 0.183 | 0.271 |
| Fast 900 mV, 85 C | 0.272 | 0.020 | 1.163 | 0.076 | 0.316 |
| Fast 900 mV, 0 C | 0.354 | 0.035 | 1.328 | 0.103 | 0.298 |

No entry in the summary has negative slack or TNS. The slow-85 worst setup
path is now the control command width adapter's `use_reg` to the event queue's
`head_data`, rather than the historical report's event-record acceptance path.
The fresh detailed report confirms 0 violations among its 20 worst setup paths.
The generated DDR timing tables are positive in every listed category/corner;
their smallest listed margin is 0.029 ns for fast-85 core hold.

**Not eligible for loading yet.** The full-flow coverage summary reports two
illegal channel-4 RX PCS clocks, no unconstrained clocks, 90 uncovered input
paths (TDI/TMS), and six uncovered output paths (TDO/LED0). The generated-clock
check identifies a missing master for `observablebyteserdesclock`: no clock
feeds the fitted `rcvdclkpma` source, so `clocktopld` is also ignored. The vendor
SDC `pmatestbussel[0]` clock filter matches nothing; PCIe RX/TX PCS multi-clock
sink attribution remains open. Other unmatched SDC filters reference absent
reset/reconfiguration objects. Do not suppress these warnings wholesale.

A generic `check_timing` additionally reports many EMIF no/multiple-clock and
I/O entries after the generated SDC disables DQS clocks for the separate DDR
analysis. These counts are not evidence of newly failing application paths;
classify them alongside the generated DDR reports. A first narrow fanout query
matched no objects and is **inconclusive**, not proof of unused illegal clocks.
The broader discovery query finds 29 channel-4 RX PCS registers/keepers, including
`syncdatain` and `SYNC_DATA_REG` objects, but its clock fanout calls on net objects
are rejected by TimeQuest. Their printed zero counts are invalid evidence of
unused clocks. A subsequent query must resolve valid register clock pins and
ancestry. The post-fit review leaves all maintained constraints unchanged.

The completed build snapshot, generated inputs, logs, reports, image and portable
check log are preserved outside disposable build output at
`<archive>`.
The next dependency is focused clock/endpoint attribution and coverage review,
then a separately reviewed volatile load and the bounded DDR check. The QSFP
CSR applicability/integration work can advance independently with TX reset-held.
