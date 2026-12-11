# Direct-slot FPGA management access

2026-10-22. Same card and boot as host SMBus discovery (internal record, not published).
The user installed the card directly in the motherboard x16 slot. No persistent
firmware, EEPROM, sensor configuration or clock configuration write occurred.

## Reusable service follow-up

The new board service (internal record, not published) now passes an isolated live
batch through its real publisher and read-only BRD1 register bank. It reports
TMP41131°C local/33.1875°C remote(unqualified), sensed bus12.196V and shunt400uV,
error_count0. All16 registers are captured in two immutable debug halves, then
the bus lease is withdrawn. Exact ABI07 restores READY at Gen1x8 with4 pages
quarantined in this latest startup. Whole-card PCIe mapping is still separate.

## Measured bus map

**CONFIRMED on our card:** our finite FPGA observer reaches all four management
targets after replacing factory firmware. Every one of28 slots finishes with
STOP, with7 ACK and21 address NACK results. There are no preflight failures,
arbitration failures, deadline errors or quarantined slots. All four SCL/SDA
pairs read high at the end. Current-pointer bytes are not device identities.

| FPGA SCL / SDA | ACK addresses | Current-pointer bytes |
| --- | --- | --- |
| N7 / P7 | 0x6e | 0x33 |
| AB24 / AC24 | 0x50 | 0x11 |
| AA25 / AB25 | 0x50 | 0x11 |
| AW26 / AV26 | 0x41,0x4c,0x51,0x6a | 0x00,0xf0,0xff,0x05 |

Each pair was tested once at each of0x41,0x4c,0x50,0x51,0x6a,0x6e,0x77.
Other addresses NACK with STOP. No pointer or data byte was transmitted.
AW26/AV26 now has measured access to the addresses identified by documented
host reads as INA219-compatible, TMP411, matching card FRU and PI6CEQ20200.
This proves access with our own FPGA design after factory firmware is replaced.
It does not isolate any earlier factory initialization of external devices.
The user confirmed the mining riser connected PCIe lane 0 and power but omitted
SMBus; that explains why its host could not see the management devices. The
exact U74 net map remains UNKNOWN.

**INFERRED:**0x77 belongs to the factory FPGA slave. It ACKed with factory
firmware through host SMBus and NACKs under our observer, which has no slave.
It is not another peripheral to discover. This does not decode its register ABI.

## Isolation and recovery

The initial responsive factory endpoint1414:b100 was Gen2x8, command0 and
unbound. Its BAR ABI was not read. The FPGA was the sole child of00:03.0.
The trial disabled only that root link, removed only its unbound endpoint,
loaded the reviewed volatile SOF and read a fixed, stable JTAG report twice.
The kernel's automatic at24/SPD client at0-0051 was temporarily unbound during
the trial and rebound in cleanup. No forced ownership or host-wide reset.

The exact trusted application SOF restores as1172:0001, ABI0.7, command0,
unbound, **Gen1x8** on this full slot. Both endpoint and root report x8.
The first restoration startup qualification finds3 bad pages and1,048,573 usable pages; memory
and application become ready and allocator result0 confirms fresh state.
Original root link control0x40 and power policy auto are restored. RAID01:00.0
remains owned by aacraid and <host-storage> remains mounted from /dev/sda1.
No DMA was attempted. Gen1x8 here does not replace the earlier x1-riser proof.

A documented host read after restoration again identifies TMP41155/12 and
reads local31°C, remote34.1875/34.125°C. INA219-compatible bus12.232V,
shunt0.67mV and calibration0 remain readable with our firmware installed.
Remote-diode route/fault qualification, shunt resistance and sensed-rail
coverage remain UNKNOWN. No amperes or watts are claimed.

## Pointer-reader finding

The existing U5-specific FPGA image reaches manufacturer register FE and returns
0x55 with status0x00005507. Device register FF returns data bits0x12 with
status0x00001227: bit5 says SDA was observed low during the final master NACK.
The controller therefore does not qualify that read as successful. Its identity
gate stops the remaining six reads; no FPGA temperature snapshot is claimed.
Eight subsequent passive samples show AW26/AV26 and N7/P7 high throughout.
The trial restores the exact application image READY, this time finding2 bad
and1,048,574 usable pages. These are per-startup maps, not a claim that bad
cells healed or that every boot finds identical pages.

**CONFIRMED in source/model:** RX_FALL previously entered ACK_RISE immediately,
so the last receive bit had only one fabric-clock low interval before NACK.
The new independent target model holds its final data bit for40ns after the
falling edge. The old ideal target released immediately and masked this defect. Old RTL
fails on an even-valued byte with the delayed target; corrected RTL holds low
for a complete configured phase and passes all five composed cases in Icarus
and Verilator. This is a legal delayed-release counterexample, not a measured
board waveform or proof of the sensor's exact internal timing. The fresh corrected image now completes all eight reads on our card:
manufacturer55, device12, config00, conversion-rate08, local31.5°C and
remote33.3125°C. Both report reads match, the identity gate passes, no abort or
NACK fault occurs, and all four passively sampled pins remain high in8/8 samples.
Remote physical location/fault qualification remains open; no status or alarm
register was read. This is a one-shot temperature measurement, not continuous
telemetry in the application image.

Corrected SOF SHA256:
`c74523393a341f8ce59388a4e6728d302a6f20d84865cf463cf6acce9634a5a7`.
USERCODE0278AAE7. The eight-worker compile succeeds in153.53s, with1,056 ALMs,
1,901 registers, no RAM/DSP/transceivers, and32 positive timing summaries
(minimum0.021ns). Fresh functional netlist and postconfiguration BSDL are
regenerated. All565 pad/bank/pull checks pass; exactly two physical open-drain
buffers at4mA/slow and only the known LED push-pull remain. The two compile
warnings concern the retained passive register and implicit/unused JTAG
primitive ports. Only reserved JTAG TDI/TMS/TDO lack external path constraints.
The QSF matches its recorded compile input except Quartus's version annotation.
The corrected-image trial restores ABI07 READY at Gen1x8, command0, with2 bad
and1,048,574 usable pages, allocator0, original root policy and at24 binding,
and RAID intact. The kernel delta contains enumeration/binding messages only,
with no new PCIe error. Full portable `SIM_JOBS=8 make check` passes with exit0, including the
shared clock-reader regressions and both temperature simulators.

## Reused image and checks

Observer SOF SHA256:
`c1229318b455abc386efb71ff04b8e7485ca0d5bbed97c62a317ded557fdf19c`.
USERCODE02A87D33. Original source, constraints, fitted netlist and reports
come unchanged from the known-address2026-10-22 archive. Offline review checks
565 pads, eight actual open-drain buffers at4mA/slow, inherited weak pulls,
sole ordinary push-pull LED, matching source hashes and32 positive timing
summaries (minimum0.021ns). It hashes the fresh runner and readout procedure.
No new Quartus compile was necessary.

The fresh runner specifically accepts this boot's factory Gen2x8 endpoint,
checks PCIe transaction-pending and command0, and requires exact application
restoration. Three saved-report decoder tests and runner syntax checks pass.
The prior paired RTL simulations and full portable suite remain archived;
the first two trials reused existing images. The subsequent final-NACK RTL
correction changes production source, and the fresh full make check passes.

Local evidence: build/direct-slot-fpga-observer-20261022/.
Durable evidence: <corpus>/docs/direct-slot-fpga-management-20261022/.
Image/build provenance, fitted reports, source, readout, rollback and host
sensor captures are retained with a SHA256 manifest. Restoration image hash:
`8a16ea308a950952e899c5c42c49ab4b25f25f6776db97ffd732c8ad5ad52477`.

## Remaining acceptance work

Use this measured access to integrate bounded card-side sensor and FRU services
with explicit validity, age, errors and host-bus arbitration. U9 configuration
is read-only evidence; do not change it while the PCIe link depends on it.
Qualify remote-sensor faults and rail/shunt scaling before publishing temperature
or power as validated application health. Host-slot bus bias dependency remains
important for use on mining risers. The new measurements close discovery gaps;
they do not yet implement these services in the combined application image.
