# External research sweep

Date: October 26, 2026. These are source findings, not new card measurements.
Pikes Peak and Storey Peak share the essential FPGA board design.
Use shared evidence directly where mappings agree; check actual revision and routing differences.

| Lead | Prior coverage | Outcome |
| --- | --- | --- |
| MLE ERD 105 | NEW | Vendor documents a Storey Peak project; public BSP and physical acceptance remain UNVERIFIED. |
| racerxdl PCIe example | NEW | Independent Gen1 x1 design and existing-pin corroboration acquired. |
| Community Linux driver | NEW | Different firmware ABI; useful DMA structure and static defects identified. |
| OCS original specification | PARTIALLY COVERED | Host modes, reset/clock groups and connector controls indexed. |
| Hidden-HIP Gist | ALREADY KNOWN | Original source pinned; no new electrical initialization requirement. |
| HPE OEM family | PARTIALLY COVERED | Official module/cable identities corroborated; no new software package. |
| Academic SDK | PARTIALLY COVERED | Public institutional indexes checked; missing ZIP/hash not acquired. |

Coverage labels describe acquisition history, not hardware qualification.

## Host x16 versus FPGA capability

CONFIRMED manufacturer specification: OCS Tray Mezzanine 2.0 defines distinct host modes.

| PCIE_CFG_ID[1:0] | Host mode |
| --- | --- |
| 00 | One x16 link |
| 01 | Two x8 links |
| 10 | Four x4 links |
| 11 | Unassigned |

The specification excludes mezzanine functional requirements from its scope.
It does not prove which mode Catapult implements or straps.
Stratix V vendor metadata allows x1, x2, x4 and x8 hard-IP configurations.
The known dual-HIP reference contains two independent x8 cores.
The racerxdl source contains one x1 core.
No examined design or captured card result establishes a single negotiated x16 endpoint.

No applicable soft-x16 or external-switch implementation was identified.
This does not prove every alternative architecture impossible.
An upstream switch port would have its own topology, not merge two hard-IP endpoints.
A factory design or trusted negotiated-width record would be needed to establish single-endpoint x16 support.

OCS Table 3 pairs reset and reference-clock indices by lane group.
In x8/x8 mode, lanes 15:8 use index 0 and lanes 7:0 use index 1.
These indices do not identify our QSF's PCIe1 and PCIe2 names.
Do not infer FPGA-ball routes from connector numbering.
The 12-volt, 36-watt limit describes that mezzanine interface, not measured Storey Peak power.

## MLE development lead

CONFIRMED vendor publication: January 31, 2026 lists ERD 3.4.10 and issue 7625.
The design identifier is `altera_storey_peak_source_full_10g_async_npap2`.
The overview lists two 10G links.
The directly fetched overview says Road Map; an indexed version says Early Access.
The changelog does not resolve this conflict or establish successful physical bring-up.

The vendor describes developer-license access to full source and detailed ERD documentation.
No public ERD 105 QSF, SDC or BSP was acquired from the checked pages and public repository index.
Do not invent clock or cage assignments from the design name.
Future package evaluation needs its revision, tool version, board constraints and actual test evidence.

## Independent PCIe sources

The racerxdl example targets `5SGSMD5K1F40C1` with Quartus 20.1.1.
Qsys and SOPC metadata agree on Gen1 x1, 100-MHz reference and `1172:00a7`.
It corroborates AF6/AF5, AB28, AV2/AV1, AU4/AU3 and M23.
Generated BAR0 data is 64 bits; BAR2 is disabled.
This differs from our CATP profile and the community DMA driver's register ABI.

NPOR is tied inactive; PERST comes from AB28.
The local RAM reset is tied inactive, while host-side reset follows HIP status.
No hand-authored SDC is listed in its QSF; generated constraints exist.
This is source corroboration, not production reset or timing acceptance.

The GPLv2 community driver matches `1172:00a7` with reference-specific subsystem IDs.
It uses MSI, a 4-MiB coherent buffer, ioctl transfers and BAR0 mmap.
Static review found these gaps:

- Completion flag cleared after GO; an early completion can be lost.
- Timeout and interruption results ignored.
- Transfer length lacks an upper bound against the allocation.
- User-copy results and important allocation failures are unchecked.
- Unchecked mmap offset can underflow unsigned resource-size arithmetic.
- Bus mastering and IRQ registration precede BAR setup and idle validation.
- Coherent memory is freed before bus mastering is cleared, without demonstrated drain.
- Opens share the buffer and completion state without transaction serialization.

Use these findings as queue acceptance requirements.
They are not runtime reproductions or permission to bind the driver.
Its BAR2 offsets do not match our DMA/CRA layout.

## Provenance limits

Official HPE PartSurfer identifies 838874-001 as a two-port 40G QSFP mezzanine pass-through module.
It identifies 838875-001 as a maintenance USB/FPGA cable.
The 835975-B21 query did not find a product in its captured response.
No new driver or electrical package was acquired.

The institutional API exposes two public pages, four home attachments and 48 home revisions.
No SDK ZIP or release hash was found in that bounded inspection.
A linked tutorial downloaded intact but requires a PDF password; its body was not inspected.
The archive-index request timed out; that is not absence evidence.
The earlier academic distribution is not automatically the Storey Peak firmware generation.

Original code and PDFs remain in the external corpus with notices and hashes.
No downloaded code, FPGA project, kernel module or notebook was executed.
See the [findings](../evidence/2026-10-26-sweep/findings.json) and [source register](../evidence/2026-10-26-sweep/sources.json).
