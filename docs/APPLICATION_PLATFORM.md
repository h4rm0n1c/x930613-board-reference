# Whole-card application platform target

## Goal

The deliverable is one reusable, application-ready demonstration system for the
whole X930613-001 card. Each usable subsystem is integrated behind a stable
application interface, deliberately held inactive with a documented safe state,
or listed as blocked by missing board evidence. An image that only proves PCIe
enumeration or toggles an LED does not meet this goal.

The first application can be a health and data-path demonstrator, but the
platform must make the card's resources available to later user designs without
rebuilding board support from scratch. Capability reporting, health events, and
configuration use one versioned control ABI shared by FPGA RTL, the Linux
driver, and user-space tools. The [control ABI draft](CONTROL_ABI.md) separates
that product interface from the existing diagnostic snapshot ABI.

## Scope rule

### Reusable card support contract — 2026-10-14

The platform should behave like a user-friendly consumer or enterprise card:
discoverable features, useful health information, predictable startup, bounded
operations, explicit errors, and recovery without losing unrelated services.
These are engineering acceptance requirements, not a claim of enterprise
reliability before hardware qualification.

Future workloads plug into board services rather than reimplementing them.
Keep the host ABI, memory allocation/retirement service, clock/reset policy,
telemetry, event delivery, and QSFP interfaces independent of application logic.
Each image reports its actual implemented and valid capabilities. Missing
sensors, settings storage, interrupts, or links must remain visibly unavailable.
Document interface versions, reset behavior, data ownership, recovery and
upgrade compatibility so later applications can reuse the same Linux tooling.

Current implementation and image state belong in [STATUS](../VALIDATION.md), and
the next measurable acceptance results belong in [NEXT_STEPS](../LIMITATIONS.md).
This document defines the enduring contract. Historical image versions,
timing iterations and source-level evidence are retained in the linked
subsystem records and status history (internal record, not published).

Requirements accumulate in this whole-card contract. A new requested quality
such as consumer-card behavior adds acceptance criteria to the relevant
subsystem; it does not replace or indefinitely defer DDR, QSFP, management,
boot, telemetry, storage, thermal, or other card work. Implementation order is
chosen by dependency and safe validation, while the final acceptance list
continues to cover every subsystem.

Use the reusable design principles (internal record, not published) to translate mature
queue, DMA-lifetime, reset-recovery and memory-failure patterns into card
requirements. They guide the implementation; they do not replace measured
board evidence or define the product ABI.

## Target system

```mermaid
flowchart LR
  Host[Linux host] <--> Driver[PCIe driver and userspace API]
  Driver <--> EP[PCIe1 endpoint: control, queues, DMA]
  EP <--> Health[Health manager and event log]
  App[Application clients] <--> Health
  Health <--> DDR[DDR3 ECC: qualification and runtime service]
  Health <--> Net[Two QSFP transceiver groups and packet path]
  Mgmt[Management and board telemetry] --> Health
  Clock[Clock, reset and cold-boot manager] --> EP
  Clock --> DDR
  Clock --> Net
  NVM[Application settings store] <--> Health
  Health --> LEDs[LEDs and documented GPIO]
```

### Processor and data-path boundary

The Nios II node reported by the current JTAG scan is part of the generated
PCIe HIP transceiver-reconfiguration subsystem (`alt_xcvr_reconfig`), not a
card-wide application CPU. The Quartus-generated PCIe system includes the
reconfiguration CPU and its local control fabric; the dual-QSFP build-only
system instantiates the same reconfiguration IP for its own transceiver
channels. These small CPUs sequence PHY calibration/reconfiguration. They do
not run the platform's DDR page allocator, runtime ECC retirement manager, or
PCIe BAR/event service.

The generated PCIe reconfiguration CPU has local M20K program RAM, not a
general application DDR mapping. Intel documents a Stratix V failure mode in
which asynchronous reset can corrupt that RAM and leave transceiver
reconfiguration busy until the FPGA is reprogrammed. The installed Quartus
25.1 source uses a synchronous CPU-reset output and an early reset-request to
gate the RAM clock enable. A test of those exact installed reset-controller
sources passes in Icarus and Verilator: the gate closes one controller cycle
before CPU reset asserts, and the reset sequence releases. This matches the
mechanisms described in the [vendor issue resolution](https://community.altera.com/kb/knowledge-base/why-does-the-transceiver-reconfiguration-controllers-reconfig-busy-output-get-st/338456),
but does not verify the physical M20K failure mode or explain the earlier host
freeze. Hardware reset injection remains **UNVERIFIED**; see the named
`pcie-reconfig-reset-sim` target and [NEXT_STEPS](../LIMITATIONS.md).

The platform supervisor, DDR qualification and memory-health services, and
PCIe control/data logic are explicit RTL blocks. The optional experimental
target crosses from the PCIe domain to an allocator-owned DDR client and
checks ownership and health before access. Its current Qsys route originates
at the stock DMA masters, not a host BAR. The first payload test can use this
route with isolated host buffers and BME scoped to the transfer; a BME-off CPU
payload test would need a different route. Production DMA still needs bounded
queues, Linux DMA-API mappings, bursts, sustained integrity and reset/error recovery.
A future management CPU can use deliberate control bridges while independent
PCIe/DDR health reporting remains available.

PCIe1 is the sole active host endpoint. PCIe2 is omitted from the fabric design,
with no assigned pins or active clocks. Gen2 x1 in the edge lane used by the
verified x1 riser is an existing diagnostic baseline. The product target is one
native Gen3 x8 endpoint on PCIe1 lane group 0. The Stratix V HIP must train
narrower links down to x1 on lane0 and rates down through Gen2 and Gen1; do not
add a separate application-level retry loop. Keep the second HIP absent and
leave its lane group unused. Qualify Gen3 x8 and x1, then test lower rates
separately. The host interface needs bounded DMA queues and a Linux driver with
reset, timeout, removal, and error recovery; BAR registers carry control and
health data, not bulk application payloads.

PCIe recovery is a separate acceptance requirement: exercise link loss,
reconfiguration with stale host configuration state, an enumerated function
whose BAR stops responding, driver probe failure, and function/root-port
recovery. Recovery must be bounded, leave bus mastering and interrupts disabled
until revalidated, avoid repeated MMIO polling against an unresponsive endpoint,
and preserve unrelated devices and host access. A successful rescan or JTAG
reload alone is not sufficient; verify config space, BAR identity and live
control reads before restoring the driver.

## Capability contract

| Subsystem | Application-ready behavior | Evidence boundary |
| --- | --- | --- |
| PCIe1 and host interface | Behave like a well-integrated consumer PCIe device: stable, truthful identity and class, standard enumeration/config-space behavior, correctly sized BARs, safe DMA mapping, interrupts, reset/recovery, and clean Linux bind/unbind. Provide a versioned control/status ABI, event path, bounded DMA queues, and userspace API. Product target: one native Gen3 x8 endpoint that trains down to x1 and Gen1 as required. | Gen2 x1 control and bounded exact-image PCIe-to-DDR integrity trials have hardware evidence. A Quartus-generated native Gen3 subsystem now routes native descriptors through the operation gate and replaces the example on-chip RAM with the maintained 4-KiB DDR page-window target; paired simulation and Qsys generation pass. Allocator/AFI/host-ABI integration, HIP CRA/config/interrupt resolution, fit, physical link qualification, QSPI boot, production queued DMA and consumer-quality recovery remain open. See [current state](../VALIDATION.md) and [DMA operation gate](DMA_OPERATION_GATE.md). |
| PCIe2 | Safely absent and reported unsupported; no second link may request host resources. | User-selected design boundary: omit the second endpoint and its resource requests. |
| DDR3 and ECC | Card performs startup qualification before exposing memory; exports tested capacity and per-card bad-page map; allocates only healthy pages; counts/corrects ECC events, scrubs safely, and retires pages at runtime. The app receives an explicit data-loss event if an uncorrectable page lacks a verified replica. | Startup qualification, page exclusion and bounded FPGA-client traffic have hardware evidence. Ten physical PCIe-to-DDR-to-host round trips passed with 8–4096-byte payloads and three deterministic patterns, followed by deferred three-page isolation and 128 full-page write/read iterations on one page. The composed PCIe/CDC/DDR service simulation also confirms that an allocated page rejected by runtime retirement returns an error without issuing another DDR command. These results do not establish production DMA, broad address coverage, live DBE retirement, scrub or PCIe fault recovery; see [DDR reliability](DDR_RELIABILITY.md) and [current state](../VALIDATION.md). |
| QSFP cages and transceivers | Both cages represented in capabilities; safe module status and transceiver health, per-lane link/BER/PCS state, and an application packet or streaming API. Unused TX paths stay inactive. | Raw-PMA and BASE-R packet paths have all-eight-lane DAC evidence on our card. Corrected request admission, bounded sessions and coherent health capture pass paired simulation and bounded physical packet trials. A retained RX drop localized between sessions remains visible; active transfer intervals passed exact integrity/error-delta checks. Combined DDR DMA/packet qualification, production lifecycle behavior and bonded 40GbE remain open. Module controls and physical cage labels remain unverified. See [current evidence](../VALIDATION.md) and [packet interface](QSFP_PACKET_ABI.md). |
| Board management and sensors | Telemetry reports FPGA/board temperatures and each mapped current/voltage/power measurement with units, calibration, validity, sample age, and thresholds. State clearly whether each reading covers a single rail or total board input. Device writes remain individually documented and reviewed. | On-die temperature acquisition/publication has card evidence. Direct-slot host reads identify TMP411/U9/card FRU and INA219-compatible voltage/shunt registers; our FPGA reaches the same management addresses and the corrected finite reader obtains TMP411 temperatures. The reusable board service (internal record, not published) passes an isolated on-card batch and fresh fitted review. BRD1 reports current by the user-confirmed R416 1 mΩ Ohm's-law scale and monitored-rail power from bus voltage times current; total-card rail coverage and remote-diode validity remain open. Whole-card integration remains open. See [current state](../VALIDATION.md) and [pin evidence](PIN_MAP.md). |
| Clocking, reset, and cold boot | Deterministic startup sequencing; status for clocks, PLL lock, DDR calibration, PCIe link, and transceiver readiness; bounded recovery and failure codes. Work after a cold power cycle without a host-side manual sequence. | Board-clock counter evidence exists; cold boot, boot-image ownership and complete reset/recovery remain open. |
| Application nonvolatile settings | Versioned settings with validation, defaults, integrity check, and recovery from invalid contents. Use a proven application-owned device/region distinct from FRU identity and configuration boot data. | Storage ownership and boot/FRU separation remain unknown. Persistent writes require explicit authorization. |
| LEDs, GPIO, presence and fault signals | Stable logical indicators for boot, readiness, health, link, and faults; expose documented inputs through status. Never infer GPIO meaning from an unverified pin name. | LED0 has hardware evidence; remaining mappings and fault indications need verification. |
| USB, JTAG, UART | Preserve the working FT232H/JTAG path and current session. Do not repurpose, drive, remux, or modify FTDI configuration. Use UART only after its fabric route is proven and isolated from USB/JTAG. | Preserve FT232H/JTAG. UART routing remains unknown; old environment repairs do not become application features. |
| Thermal and electrical protection | Report telemetry validity and enforce conservative limits; expose degraded and over-temperature states. Validate airflow and load behavior before long-duration DDR or QSFP operation. | Airflow is user-reported. On-die telemetry is measured; characterized board limits and production thermal/electrical protection remain open. |

## Runtime guarantees

The host must not see application memory as ready until the FPGA completes its
selected startup screen and knows which pages it may allocate. Report coverage
and duration so a quick screen is not confused with a full memory test. Every
DDR client passes through the health manager. It blocks new requests to a
retired page and reports affected handles. It may remap data only after
validating a replica or checkpoint; otherwise it reports data loss while
keeping unrelated pages and the PCIe control plane alive.

PCIe reset, host driver restart, QSFP link loss, invalid settings, sensor read
failure, and DDR page retirement each need defined status and recovery behavior.
Simulate hardware-independent blocks before integration. Then build one
integrated Quartus target containing the selected platform blocks and shared
ABI; per-subsystem images remain diagnostic tools, not the end product.

The initial `platform_supervisor` RTL models the shared startup and health gate.
Its states are `WAIT_CLOCK → WAIT_DDR → QUALIFY → READY`; DDR calibration,
startup-test, page-map, or DDR-manager failures enter `DEGRADED`, where control
and non-memory applications remain available but memory access is disabled.
A recovered, valid page map with usable pages can return the supervisor to
`READY`. A platform-wide fatal condition enters latched `FAILED` while leaving
the control/diagnostic path available. Thermal inhibit combinationally blocks
application and memory access without removing control. Capability warnings or
quarantined pages mark service degraded without disabling healthy memory. These
are RTL policy semantics; current hardware acceptance is recorded separately.
All status inputs must be synchronized by their subsystem wrappers. An inactive
thermal-inhibit input does not establish physical over-temperature protection.

## Acceptance evidence

The platform is application-ready when the repository contains a reproducible
Quartus 25.1 build, source-level constraints and generated-IP inputs, a stable
ABI specification, host driver and user-space tools, and automated tests for
the state machines and interfaces. Hardware evidence must then show:

1. cold QSPI boot and PCIe1 Gen3 x8 enumeration with the Adaptec still
   operational; qualify Gen3 x1 with only lane0 connected and host-limited Gen2
   and Gen1 separately. Verify config-space identity, BAR sizing, Linux
   binding/unbinding, interrupt delivery, DMA safety above the diagnostic
   address limit, and recovery from link/reset events as part of host
   compatibility acceptance;
2. startup qualification, page-map publication, allocation exclusion, ECC
   correction/retirement reporting, and workload recovery from a replica;
3. bounded sustained bidirectional DMA with integrity checks, reset and timeout
   recovery, without the current 1-MiB diagnostic address limit;
4. both QSFP groups identified and characterized, then link, lane health, packet
   transfer, and error counters when cable/module tests are available;
5. valid, timestamped temperature and power telemetry with reviewed thresholds;
6. settings survive supported cold boots and recover from invalid data, after
   an explicitly reviewed storage implementation is authorized;
7. LED and fault reporting agrees with measured card state while USB/JTAG
   remains usable.

Label results **CONFIRMED**, **COMMUNITY-CONFIRMED**, **INFERRED**,
**UNVERIFIED**, or **UNKNOWN**, as defined in [STATUS](../VALIDATION.md). A software
compile is not hardware acceptance. A volatile `.sof` load remains a separately
reviewed operation. Ordinary builds and tests never write hardware.

## Implementation state

Use [STATUS](../VALIDATION.md) for the current image, source checkpoint and proven
boundaries. Use [NEXT_STEPS](../LIMITATIONS.md) for the acceptance matrix. Keep
superseded build results in history so this contract does not accumulate
conflicting descriptions of what is currently running.
