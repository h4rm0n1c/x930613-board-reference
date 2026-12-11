#!/usr/bin/env python3
"""Add the bounded platform control component to a newly generated inventory Qsys."""
import os
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from dma_transport_profile import native_beat_bytes

path = Path(sys.argv[1])
gen = os.environ.get("PLATFORM_PCIE_GEN", "2")
if gen not in ("2", "3"):
    raise SystemExit("PLATFORM_PCIE_GEN must be 2 or 3")
control_pipeline = os.environ.get("PLATFORM_CONTROL_PIPELINE", "0")
if control_pipeline not in ("0", "1"):
    raise SystemExit("PLATFORM_CONTROL_PIPELINE must be 0 or 1")
# Control-plane clock: "pcie" keeps platform_control on the HIP coreclkout;
# "board" moves it (and its 32-bit CSR pipeline stage) to an exported control
# clock, to keep control logic off the HIP clock. Qsys inserts the BAR0 clock crossing; the
# top level re-clocks every platform_control conduit (pcie1_inventory_top.sv,
# CATAPULT_CONTROL_CLOCK_SPLIT).
control_clock = os.environ.get("PLATFORM_CONTROL_CLOCK", "pcie")
if control_clock not in ("pcie", "board"):
    raise SystemExit("PLATFORM_CONTROL_CLOCK must be pcie or board")
if control_clock == "board" and gen != "3":
    # Gen2 couples the event interrupt and DMA error conduit to coreclkout.
    raise SystemExit("PLATFORM_CONTROL_CLOCK=board requires PLATFORM_PCIE_GEN=3")
dma_target = os.environ.get("PLATFORM_DDR_DMA_TARGET", "0")
if dma_target not in ("0", "1"):
    raise SystemExit("PLATFORM_DDR_DMA_TARGET must be 0 or 1")
dma_host_pipeline = os.environ.get("PLATFORM_DMA_HOST_PIPELINE", "0")
if dma_host_pipeline not in ("0", "1"):
    raise SystemExit("PLATFORM_DMA_HOST_PIPELINE must be 0 or 1")
# Gen3 DMA uses the native descriptor controller, gate and page-window target
# composed by prepare-gen3-dma-platform-seed.py; the Gen2 stock-DMA target and
# host pipeline below do not apply.
if gen == "3" and dma_host_pipeline == "1":
    raise SystemExit("Gen3 DMA has no Gen2 host pipeline")
if dma_host_pipeline == "1" and dma_target != "1":
    raise SystemExit("DMA host pipeline requires the explicit DDR DMA target")
qsfp_diagnostics = os.environ.get("PLATFORM_QSFP_DIAGNOSTICS", "0")
if qsfp_diagnostics not in ("0", "1"):
    raise SystemExit("PLATFORM_QSFP_DIAGNOSTICS must be 0 or 1")
qsfp_native = os.environ.get("PLATFORM_QSFP_NATIVE", "0")
if qsfp_native not in ("0", "1"):
    raise SystemExit("PLATFORM_QSFP_NATIVE must be 0 or 1")
if qsfp_native == "1" and qsfp_diagnostics == "1":
    raise SystemExit("Native and reset-held QSFP modes are mutually exclusive")
qsfp_packets = os.environ.get("PLATFORM_QSFP_PACKETS", "0")
if qsfp_packets not in ("0", "1"):
    raise SystemExit("PLATFORM_QSFP_PACKETS must be 0 or 1")
if sum(int(x) for x in (qsfp_native, qsfp_diagnostics, qsfp_packets)) > 1:
    raise SystemExit("QSFP packet, native and reset-held modes are mutually exclusive")
temperature = os.environ.get("PLATFORM_TEMPERATURE", "0")
if temperature not in ("0", "1"):
    raise SystemExit("PLATFORM_TEMPERATURE must be 0 or 1")
if qsfp_packets == "1" and temperature != "1":
    raise SystemExit("Packet ABI 0.11 requires temperature service")
native_tx_mask = os.environ.get("PLATFORM_QSFP_NATIVE_TX_MASK", "0")
try:
    native_tx_mask_value = int(native_tx_mask, 0)
except ValueError:
    raise SystemExit("PLATFORM_QSFP_NATIVE_TX_MASK must be an integer 0..255")
if not 0 <= native_tx_mask_value <= 255:
    raise SystemExit("PLATFORM_QSFP_NATIVE_TX_MASK must be an integer 0..255")
# Video DMA (docs/GOBLINDMA_PLATFORM.md): the seed is the Avalon-ST 256 HIP
# (prepare-gen3-goblindma-platform-seed.py). goblindma_top, outside this system, owns
# both BARs; every BAR0 service hangs off an exported Avalon-MM slave
# (goblindma_bar0) on the board control clock, driven by goblindma's BAR0 master.
goblindma = os.environ.get("PLATFORM_GOBLINDMA", "0")
if goblindma not in ("0", "1"):
    raise SystemExit("PLATFORM_GOBLINDMA must be 0 or 1")
if goblindma == "1" and (gen != "3" or dma_target != "1" or control_clock != "board"
                    or control_pipeline != "0"):
    raise SystemExit("PLATFORM_GOBLINDMA=1 requires Gen3, the DDR DMA target, the board "
                     "control clock and no control pipeline")
tree = ET.parse(path)
root = tree.getroot()
if goblindma == "1":
    hip = root.find("module[@name='DUT']")
    if hip is None or hip.get("kind") != "altera_pcie_sv_hip_ast":
        raise SystemExit("PLATFORM_GOBLINDMA requires the Avalon-ST DUT HIP")
    if any(c.get("start", "").startswith("DUT.Rxm") for c in root.findall("connection")):
        raise SystemExit("The Avalon-ST seed cannot carry Rxm routes")
elif gen == "3":
    hip = root.find("module[@name='DUT']")
    if hip is None or hip.get("kind") != "altera_pcie_256_hip_avmm":
        raise SystemExit("Gen3 requires the native 256-bit DUT HIP")
    if root.find("module[@name='dma_0']") is not None:
        raise SystemExit("Gen3 cannot contain the Gen2 DMA controller")
    native_dma = root.find("module[@name='dma_control_0']") is not None
    if native_dma != (dma_target == "1"):
        raise SystemExit("Gen3 DMA target requires exactly the composed native DMA seed")
    if native_dma:
        # BAR2 carries both the Intel descriptor CSRs and the gate control
        # port; let Qsys register the deeper response mux at 250 MHz.
        latency = [r for r in root.findall("interconnectRequirement")
                   if r.get("name") == "qsys_mm.maxAdditionalLatency"]
        if len(latency) != 1:
            raise SystemExit("Gen3 DMA seed must carry one maxAdditionalLatency requirement")
        latency[0].set("value", "2")
    # The native controller writes descriptor status to host memory through
    # Txs (RdDCM/WrDCM masters); nothing else may reach Txs or the IRQ port.
    native_txs = {"dma_control_0.RdDCM_Master", "dma_control_0.WrDCM_Master"} if native_dma else set()
    if any(c.get("start", "").startswith("DUT.RxmIrq") or
           (c.get("end") == "DUT.Txs" and c.get("start") not in native_txs)
           for c in root.findall("connection")):
        raise SystemExit("Gen3 cannot contain Gen2 IRQ or Txs routes")
    if not native_dma and any(c.get("start", "").startswith("DUT.Rxm_BAR2")
                              for c in root.findall("connection")):
        raise SystemExit("Gen3 stage 1 cannot contain a BAR2 route")
if any(c.get("start") == "DUT.Rxm_BAR0" for c in root.findall("connection")):
    raise SystemExit("BAR0 already connected; refusing an ambiguous platform map")
module = ET.Element("module", name="platform_control", kind="catapult_platform_control",
                    version="0.8", enabled="1")
ET.SubElement(module, "parameter", name="IMAGE_ID", value="33554435")  # 0x02000003
allocation_service = os.environ.get("PLATFORM_ALLOCATION_SERVICE", "0")
if allocation_service not in ("0", "1"):
    raise SystemExit("PLATFORM_ALLOCATION_SERVICE must be 0 or 1")
ET.SubElement(module, "parameter", name="ALLOCATION_SERVICE_PRESENT",
              value=allocation_service)
# goblindma has no BAR0 page window; its DDR access is checked per line in the
# AFI domain (goblindma_ddr_lease).
ET.SubElement(module, "parameter", name="DDR_DMA_SERVICE_PRESENT",
              value="0" if goblindma == "1" else dma_target)
# A zero profile preserves legacy/manual generation. The maintained build
# supplies the first generated core, then checks the final regenerated ports.
dma_rtl = os.environ.get("PLATFORM_DMA_RTL")
if gen == "3" and dma_target == "1":
    # The BAR0 "DMA1" transport profile describes the Gen2 stock-DMA ABI. Keep
    # it absent on Gen3 (beat 0) so Gen2 host tools never drive the native
    # BAR2 controller; the page window itself stays enabled.
    dma_beat = 0
else:
    dma_beat = native_beat_bytes(Path(dma_rtl).read_text()) if dma_target == "1" and dma_rtl else 0
if dma_host_pipeline == "1" and not dma_beat:
    raise SystemExit("DMA host pipeline requires generated DMA ports to establish its width")
ET.SubElement(module, "parameter", name="DDR_DMA_NATIVE_BEAT_BYTES", value=str(dma_beat))
ET.SubElement(module, "parameter", name="QSFP_DIAGNOSTICS_PRESENT", value=qsfp_diagnostics)
ET.SubElement(module, "parameter", name="QSFP_NATIVE_PRESENT", value=qsfp_native)
ET.SubElement(module, "parameter", name="TEMPERATURE_PRESENT", value=temperature)
ET.SubElement(module, "parameter", name="QSFP_PACKETS_PRESENT", value=qsfp_packets)
interface = ET.Element("interface", name="platform_health", internal="platform_control.health",
                       type="conduit", dir="end")
window_export = ET.Element("interface", name="platform_ddr_dma_window",
                           internal="platform_control.ddr_dma_window",
                           type="conduit", dir="end")
allocation_export = ET.Element("interface", name="platform_allocation",
                               internal="platform_control.allocation",
                               type="conduit", dir="end")
dma_status_export = ET.Element("interface", name="platform_dma_status",
                               internal="platform_control.dma_status",
                               type="conduit", dir="end")
qsfp_export = ET.Element("interface", name="platform_qsfp_diagnostics",
                          internal="platform_control.qsfp_diagnostics", type="conduit", dir="end")
first_interface = root.find("interface")
first_section = first_interface if first_interface is not None else root.find("connection")
root.insert(list(root).index(first_section), module)
# Insertions are normalized to the vendor schema order before serialization.
root.insert(list(root).index(root.find("connection")), qsfp_export)
first_connection = root.find("connection")
root.insert(list(root).index(first_connection), interface)
first_connection = root.find("connection")
root.insert(list(root).index(first_connection), window_export)
first_connection = root.find("connection")
root.insert(list(root).index(first_connection), allocation_export)
first_connection = root.find("connection")
root.insert(list(root).index(first_connection), dma_status_export)
for kind, start, end in (("avalon", "DUT.Rxm_BAR0", "platform_control.control"),
                         ("clock", "DUT.coreclkout", "platform_control.clock"),
                         ("reset", "DUT.nreset_status", "platform_control.reset")):
    connection = ET.Element("connection", kind=kind, version="25.1", start=start, end=end)
    if kind == "avalon":
        for name, value in (("baseAddress", "0"), ("arbitrationPriority", "1"), ("defaultConnection", "false")):
            ET.SubElement(connection, "parameter", name=name, value=value)
    requirement = root.find("interconnectRequirement")
    root.insert(list(root).index(requirement) if requirement is not None else len(root), connection)

# Register commands and responses at the control boundary. This is the same
# installed Avalon-MM component used in the earlier disposable timing probe,
# now generated from maintained inputs. Keep a native-width ingress stage
# and a32-bit stage at the CSR slave, isolating both sides of width conversion.
if control_pipeline == "1":
    pipe_name = "control_pipe"
    if any(m.get("name") == pipe_name for m in root.findall("module")):
        raise SystemExit("Control pipeline already exists; refusing duplicate insertion")
    pipe = ET.Element("module", name=pipe_name, kind="altera_avalon_mm_bridge",
                      version="25.1", enabled="1")
    for name, value in {
        "DATA_WIDTH": str(dma_beat * 8) if dma_beat else "64",
        "SYMBOL_WIDTH": "8", "ADDRESS_WIDTH": "32",
        "USE_AUTO_ADDRESS_WIDTH": "1", "ADDRESS_UNITS": "SYMBOLS",
        "MAX_BURST_SIZE": "1", "MAX_PENDING_RESPONSES": "1",
        "PIPELINE_COMMAND": "1", "PIPELINE_RESPONSE": "1", "USE_RESPONSE": "0",
    }.items():
        ET.SubElement(pipe, "parameter", name=name, value=value)
    first_interface = root.find("interface")
    root.insert(list(root).index(first_interface), pipe)
    route = next(c for c in root.findall("connection")
                 if c.get("start") == "DUT.Rxm_BAR0" and
                 c.get("end") == "platform_control.control")
    route.set("end", f"{pipe_name}.s0")
    for kind, start, end in (
        ("avalon", f"{pipe_name}.m0", "platform_control.control"),
        ("clock", "DUT.coreclkout", f"{pipe_name}.clk"),
        ("reset", "DUT.nreset_status", f"{pipe_name}.reset"),
    ):
        connection = ET.Element("connection", kind=kind, version="25.1",
                                start=start, end=end)
        if kind == "avalon":
            for name, value in (("baseAddress", "0"),
                                ("arbitrationPriority", "1"),
                                ("defaultConnection", "false")):
                ET.SubElement(connection, "parameter", name=name, value=value)
        requirement = root.find("interconnectRequirement")
        root.insert(list(root).index(requirement) if requirement is not None
                    else len(root), connection)

    csr_name = "control_csr_pipe"
    if any(m.get("name") == csr_name for m in root.findall("module")):
        raise SystemExit("CSR control pipeline already exists")
    csr = ET.SubElement(root, "module", name=csr_name,
                        kind="altera_avalon_mm_bridge", version="25.1", enabled="1")
    for parameter in root.find("module[@name='control_pipe']").findall("parameter"):
        copy = ET.fromstring(ET.tostring(parameter))
        if copy.get("name") == "DATA_WIDTH":
            copy.set("value", "32")
        csr.append(copy)
    route = next(c for c in root.findall("connection")
                 if c.get("start") == "control_pipe.m0" and c.get("end") == "platform_control.control")
    route.set("end", csr_name + ".s0")
    for kind, start, end in (
        ("avalon", csr_name + ".m0", "platform_control.control"),
        ("clock", "DUT.coreclkout", csr_name + ".clk"),
        ("reset", "DUT.nreset_status", csr_name + ".reset"),
    ):
        connection = ET.SubElement(root, "connection", kind=kind, version="25.1", start=start, end=end)
        if kind == "avalon":
            for name, value in (("baseAddress", "0x0"), ("arbitrationPriority", "1"), ("defaultConnection", "false")):
                ET.SubElement(connection, "parameter", name=name, value=value)

if goblindma == "1":
    bar0 = ET.Element("module", name="goblindma_bar0", kind="altera_avalon_mm_bridge",
                      version="25.1", enabled="1")
    for name, value in {
        "DATA_WIDTH": "32", "SYMBOL_WIDTH": "8", "ADDRESS_WIDTH": "16",
        "USE_AUTO_ADDRESS_WIDTH": "0", "ADDRESS_UNITS": "SYMBOLS",
        "MAX_BURST_SIZE": "1", "MAX_PENDING_RESPONSES": "1",
        "PIPELINE_COMMAND": "1", "PIPELINE_RESPONSE": "1", "USE_RESPONSE": "0",
    }.items():
        ET.SubElement(bar0, "parameter", name=name, value=value)
    root.insert(list(root).index(root.find("interface")), bar0)
    root.insert(list(root).index(root.find("connection")),
                ET.Element("interface", name="goblindma_bar0", internal="goblindma_bar0.s0",
                           type="avalon", dir="end"))
    # Clock and reset come from the control bridges below, like platform_control.
    for kind, start in (("clock", "DUT.coreclkout"), ("reset", "DUT.nreset_status")):
        root.append(ET.Element("connection", kind=kind, version="25.1", start=start,
                               end="goblindma_bar0." + ("clk" if kind == "clock" else "reset")))

if control_clock == "board":
    moved = {"platform_control"} | ({"goblindma_bar0"} if goblindma == "1" else set()) | ({"control_csr_pipe"} if control_pipeline == "1" else set())
    for name, kind, parameters in (
        ("control_clock_bridge", "altera_clock_bridge", {"EXPLICIT_CLOCK_RATE": "125000000", "NUM_CLOCK_OUTPUTS": "1"}),
        ("control_reset_bridge", "altera_reset_bridge", {"ACTIVE_LOW_RESET": "1", "SYNCHRONOUS_EDGES": "deassert", "NUM_RESET_OUTPUTS": "1"}),
    ):
        bridge = ET.Element("module", name=name, kind=kind, version="25.1", enabled="1")
        for key, value in parameters.items():
            ET.SubElement(bridge, "parameter", name=key, value=value)
        root.insert(list(root).index(root.find("interface")), bridge)
    for name, internal in (("control_clock", "control_clock_bridge.in_clk"),
                           ("control_reset", "control_reset_bridge.in_reset")):
        exported = ET.Element("interface", name=name, internal=internal,
                              type=name.split("_")[1], dir="end")
        root.insert(list(root).index(root.find("connection")), exported)
    rewired = 0
    for route in root.findall("connection"):
        target = route.get("end", "").split(".")[0]
        if target not in moved or route.get("kind") not in ("clock", "reset"):
            continue
        expected = "DUT.coreclkout" if route.get("kind") == "clock" else "DUT.nreset_status"
        if route.get("start") != expected:
            raise SystemExit(f"Unexpected {route.get('kind')} source for {route.get('end')}")
        route.set("start", "control_clock_bridge.out_clk" if route.get("kind") == "clock"
                  else "control_reset_bridge.out_reset")
        rewired += 1
    if rewired != 2 * len(moved):
        raise SystemExit("Control clock split did not find every control clock/reset route")
    connection = ET.Element("connection", kind="clock", version="25.1",
                            start="control_clock_bridge.out_clk", end="control_reset_bridge.clk")
    requirement = root.find("interconnectRequirement")
    root.insert(list(root).index(requirement) if requirement is not None else len(root), connection)

# Native qualification has an independent board clock/reset. Qsys must insert
# a clock-crossing interconnect between the PCIe master and this slave; inspect
# the generated adapters and their reset handling before physical acceptance.
# Never expose this peripheral to stock DMA masters or share its address with
# the 4-KiB platform window. Ordinary generation/builds do not access hardware.
if qsfp_native == "1" or qsfp_packets == "1":
    service = "qsfp_packet" if qsfp_packets == "1" else "qsfp_native"
    native = ET.Element("module", name=service, kind="catapult_" + service,
                        version="0.1", enabled="1")
    ET.SubElement(native, "parameter", name="ROUTED_TX_MASK", value=str(native_tx_mask_value))
    root.insert(list(root).index(root.find("interface")), native)
    for bridge_name, kind, parameters in (
        ("native_clock_bridge", "altera_clock_bridge", {"EXPLICIT_CLOCK_RATE": "125000000", "NUM_CLOCK_OUTPUTS": "1"}),
        ("native_reset_bridge", "altera_reset_bridge", {"ACTIVE_LOW_RESET": "1", "SYNCHRONOUS_EDGES": "deassert", "NUM_RESET_OUTPUTS": "1"}),
    ):
        bridge = ET.Element("module", name=bridge_name, kind=kind, version="25.1", enabled="1")
        for name, value in parameters.items():
            ET.SubElement(bridge, "parameter", name=name, value=value)
        root.insert(list(root).index(root.find("interface")), bridge)
    for name, internal, kind in (
        ("native_clock", "native_clock_bridge.in_clk", "clock"),
        ("native_reset", "native_reset_bridge.in_reset", "reset"),
        ("native_pins", service + ".pins", "conduit"),
    ):
        exported = ET.Element("interface", name=name, internal=internal,
                              type=kind, dir="end")
        root.insert(list(root).index(root.find("connection")), exported)
    for kind, start, end in (
        ("clock", "native_clock_bridge.out_clk", service + ".clock"),
        ("clock", "native_clock_bridge.out_clk", "native_reset_bridge.clk"),
        ("reset", "native_reset_bridge.out_reset", service + ".reset"),
    ):
        connection = ET.Element("connection", kind=kind, version="25.1", start=start, end=end)
        requirement = root.find("interconnectRequirement")
        root.insert(list(root).index(requirement) if requirement is not None else len(root), connection)
    native_route = ET.Element("connection", kind="avalon", version="25.1",
                             start="DUT.Rxm_BAR0", end=service + ".control")
    for name, value in (("baseAddress", "0x1000"), ("arbitrationPriority", "1"),
                        ("defaultConnection", "false")):
        ET.SubElement(native_route, "parameter", name=name, value=value)
    requirement = root.find("interconnectRequirement")
    root.insert(list(root).index(requirement) if requirement is not None else len(root), native_route)

if temperature == "1":
    sensor = ET.Element("module", name="temperature", kind="catapult_temperature",
                        version="0.1", enabled="1")
    root.insert(list(root).index(root.find("interface")), sensor)
    for name, kind, parameters in (
        ("temperature_clock_bridge", "altera_clock_bridge", {"EXPLICIT_CLOCK_RATE": "125000000", "NUM_CLOCK_OUTPUTS": "1"}),
        ("temperature_reset_bridge", "altera_reset_bridge", {"ACTIVE_LOW_RESET": "1", "SYNCHRONOUS_EDGES": "deassert", "NUM_RESET_OUTPUTS": "1"}),
    ):
        bridge = ET.Element("module", name=name, kind=kind, version="25.1", enabled="1")
        for key, value in parameters.items():
            ET.SubElement(bridge, "parameter", name=key, value=value)
        root.insert(list(root).index(root.find("interface")), bridge)
    for name, internal, kind in (
        ("temperature_clock", "temperature_clock_bridge.in_clk", "clock"),
        ("temperature_reset", "temperature_reset_bridge.in_reset", "reset"),
        ("temperature_health", "temperature.health", "conduit"),
    ):
        exported = ET.Element("interface", name=name, internal=internal, type=kind, dir="end")
        root.insert(list(root).index(root.find("connection")), exported)
    for kind, start, end in (
        ("clock", "temperature_clock_bridge.out_clk", "temperature.clock"),
        ("clock", "temperature_clock_bridge.out_clk", "temperature_reset_bridge.clk"),
        ("reset", "temperature_reset_bridge.out_reset", "temperature.reset"),
        ("avalon", "DUT.Rxm_BAR0", "temperature.control"),
    ):
        route = ET.Element("connection", kind=kind, version="25.1", start=start, end=end)
        if kind == "avalon":
            for key, value in (("baseAddress", "0x2000"), ("arbitrationPriority", "1"), ("defaultConnection", "false")):
                ET.SubElement(route, "parameter", name=key, value=value)
        requirement = root.find("interconnectRequirement")
        root.insert(list(root).index(requirement) if requirement is not None else len(root), route)

# Route the queue's level-pending signal into the PCIe HIP interrupt input.
# Qsys merges this with the existing DMA interrupt and assigns a distinct
# interrupt number. MSI remains a host-negotiated transport; polling the event
# queue continues to work when the host disables interrupts.
if gen == "2":
    if not any(c.get("start") == "DUT.RxmIrq" and c.get("end") == "dma_0.irq"
               for c in root.findall("connection")):
        raise SystemExit("Expected DMA interrupt route to DUT.RxmIrq is missing")
    if any(c.get("start") == "DUT.RxmIrq" and
           c.get("end") == "platform_control.event_interrupt"
           for c in root.findall("connection")):
        raise SystemExit("Platform event interrupt is already connected")
    irq = ET.Element("connection", kind="interrupt", version="25.1",
                     start="DUT.RxmIrq", end="platform_control.event_interrupt")
    ET.SubElement(irq, "parameter", name="irqNumber", value="1")
    requirement = root.find("interconnectRequirement")
    root.insert(list(root).index(requirement) if requirement is not None else len(root), irq)

# Optional no-burst PCIe-to-DDR target behind the owned-page service.
# This reserves one 4-KiB DMA aperture after the HIP's 2-MiB host window. It
# is not a full DDR address map. The composite top connects its client to the
# DDR service only when CATAPULT_DDR_DMA_TARGET is enabled. Generation itself
# never accesses hardware; a separately reviewed image can carry real traffic.
if dma_target == "1" and gen != "3":
    dma = next((m for m in root.findall("module") if m.get("name") == "dma_0"), None)
    if dma is None:
        raise SystemExit("Expected stock dma_0 instance is missing")
    target_name = "ddr_dma_target"
    if any(m.get("name") == target_name for m in root.findall("module")):
        raise SystemExit("DDR DMA target already exists; refusing duplicate insertion")
    module = ET.Element("module", name=target_name,
                        kind="catapult_ddr_dma_avalon_target", version="0.2",
                        enabled="1")
    ET.SubElement(module, "parameter", name="HOST_PIPELINE_PRESENT", value=dma_host_pipeline)
    ET.SubElement(module, "parameter", name="DDR_PIPELINE_PRESENT", value=dma_host_pipeline)
    exported = ET.Element("interface", name="ddr_dma_client",
                          internal=f"{target_name}.ddr_client", type="conduit", dir="end")
    first_interface = root.find("interface")
    first_section = first_interface if first_interface is not None else root.find("connection")
    root.insert(list(root).index(first_section), module)
    root.remove(window_export)
    first_connection = root.find("connection")
    root.insert(list(root).index(first_connection), exported)

    host_slave = "dma_host_pipe.s0" if dma_host_pipeline == "1" else "DUT.Txs"
    ddr_slave = "dma_ddr_pipe.s0" if dma_host_pipeline == "1" else "ddr_dma_target.target"
    mappings = {
        "readAddressMap": (
            f"<address-map><slave name='{host_slave}' start='0x0' end='0x200000' />"
            f"<slave name='{ddr_slave}' start='0x200000' end='0x201000' />"
            "</address-map>"),
        "writeAddressMap": (
            f"<address-map><slave name='{host_slave}' start='0x0' end='0x200000' />"
            f"<slave name='{ddr_slave}' start='0x200000' end='0x201000' />"
            "</address-map>"),
    }
    for name, value in mappings.items():
        parameter = next((p for p in dma.findall("parameter") if p.get("name") == name), None)
        if parameter is None:
            raise SystemExit(f"Missing required dma_0 parameter {name}")
        parameter.set("value", value)
    for name, value in (("readSlaveAddressWidthMax", "22"),
                        ("writeSlaveAddressWidthMax", "22")):
        parameter = next((p for p in dma.findall("parameter") if p.get("name") == name), None)
        if parameter is None:
            raise SystemExit(f"Missing required dma_0 parameter {name}")
        parameter.set("value", value)

    # Replace the stock 4-KiB on-chip RAM test target with the DDR adapter at
    # the same 2-MiB boundary. The HIP Txs window remains at address zero.
    for connection in root.findall("connection"):
        if "onchip_memory" in connection.get("start", "") or \
                "onchip_memory" in connection.get("end", ""):
            root.remove(connection)
        elif connection.get("end") == "DUT.Txs" and connection.get("start") in {
                "dma_0.read_master", "dma_0.write_master"}:
            base = next((p for p in connection.findall("parameter")
                         if p.get("name") == "baseAddress"), None)
            if base is None:
                raise SystemExit("DMA-to-HIP connection is missing its base address")
            base.set("value", "0x0")
    onchip = next((m for m in root.findall("module")
                   if m.get("name") == "onchip_memory"), None)
    if onchip is not None:
        root.remove(onchip)

    new_connections = (
        ("avalon", "dma_0.read_master", f"{target_name}.target"),
        ("avalon", "dma_0.write_master", f"{target_name}.target"),
        ("conduit", "platform_control.ddr_dma_window", f"{target_name}.window"),
        ("clock", "DUT.coreclkout", f"{target_name}.clock"),
        ("reset", "DUT.nreset_status", f"{target_name}.reset"),
    )
    for kind, start, end in new_connections:
        connection = ET.Element("connection", kind=kind, version="25.1",
                                start=start, end=end)
        if kind == "avalon":
            base_address = "0x200000" if end == f"{target_name}.target" else "0x0"
            for name, value in (("baseAddress", base_address),
                                ("arbitrationPriority", "1"),
                                ("defaultConnection", "false")):
                ET.SubElement(connection, "parameter", name=name, value=value)
        requirement = root.find("interconnectRequirement")
        root.insert(list(root).index(requirement) if requirement is not None else len(root),
                    connection)

# Register both DMA routes: HIP credit logic and DDR waitrequest must not
# feed the DMA FIFO through the whole generated arbitration/burst fabric.
# Both observers extend the selector interlock through accepted buffered work.
if dma_host_pipeline == "1":
    for pipe_name, downstream, address_width, base_address, health in (
        ("dma_host_pipe", "DUT.Txs", "21", 0, "host_path"),
        ("dma_ddr_pipe", "ddr_dma_target.target", "12", 0x200000, "ddr_path"),
    ):
        if any(m.get("name") == pipe_name for m in root.findall("module")):
            raise SystemExit("DMA pipeline already exists: " + pipe_name)
        routes = [c for c in root.findall("connection")
                  if c.get("kind") == "avalon" and c.get("end") == downstream]
        if sorted(c.get("start") for c in routes) != ["dma_0.read_master", "dma_0.write_master"]:
            raise SystemExit("DMA pipeline requires exactly the two stock DMA routes: " + downstream)
        for route in routes:
            base = route.find("parameter[@name='baseAddress']")
            if base is None or int(base.get("value"), 0) != base_address:
                raise SystemExit("DMA pipeline requires the established aperture: " + downstream)
            route.set("end", pipe_name + ".s0")
        pipe = ET.SubElement(root, "module", name=pipe_name, kind="catapult_dma_host_pipeline",
                             version="0.1", enabled="1")
        for name, value in {"DATA_WIDTH": str(dma_beat * 8), "ADDRESS_WIDTH": address_width}.items():
            ET.SubElement(pipe, "parameter", name=name, value=value)
        for kind, start, end in (
            ("avalon", pipe_name + ".m0", downstream),
            ("clock", "DUT.coreclkout", pipe_name + ".clock"),
            ("reset", "DUT.nreset_status", pipe_name + ".reset"),
            ("conduit", pipe_name + ".health", "ddr_dma_target." + health),
        ):
            connection = ET.SubElement(root, "connection", kind=kind, version="25.1", start=start, end=end)
            if kind == "avalon":
                for name, value in (("baseAddress", "0x0"), ("arbitrationPriority", "1"), ("defaultConnection", "false")):
                    ET.SubElement(connection, "parameter", name=name, value=value)

if control_pipeline == "1":
    # Keep every BAR0 service behind the native ingress, including services
    # added after platform_control. Preserve their actual addresses and their
    # separate board-clock crossings; only the PCIe-side master changes.
    for route in root.findall("connection"):
        if (route.get("kind") == "avalon" and
                route.get("start") == "DUT.Rxm_BAR0" and
                route.get("end") != "control_pipe.s0"):
            route.set("start", "control_pipe.m0")

    if gen == "2":
        # BAR2 also fans out to width/burst adapters (CRA, DMA CSRs, inventory).
        # Its independent native-width ingress isolates that fabric from the HIP
        # limiter. Do not change addresses or narrow the master's legal bursts.
        bar2_name = "bar2_pipe"
        if any(m.get("name") == bar2_name for m in root.findall("module")):
            raise SystemExit("BAR2 control pipeline already exists")
        bar2_routes = [c for c in root.findall("connection")
                       if c.get("kind") == "avalon" and c.get("start") == "DUT.Rxm_BAR2"]
        if (not bar2_routes or len({c.get("end") for c in bar2_routes}) != len(bar2_routes)):
            raise SystemExit("BAR2 pipeline requires unique existing control routes")
        for route in bar2_routes:
            route.set("start", bar2_name + ".m0")
        bar2 = ET.SubElement(root, "module", name=bar2_name,
                            kind="altera_avalon_mm_bridge", version="25.1", enabled="1")
        for parameter in root.find("module[@name='control_pipe']").findall("parameter"):
            copy = ET.fromstring(ET.tostring(parameter))
            if copy.get("name") == "MAX_BURST_SIZE":
                copy.set("value", "128")
            elif copy.get("name") == "MAX_PENDING_RESPONSES":
                copy.set("value", "8")
            bar2.append(copy)
        for kind, start, end in (
            ("avalon", "DUT.Rxm_BAR2", bar2_name + ".s0"),
            ("clock", "DUT.coreclkout", bar2_name + ".clk"),
            ("reset", "DUT.nreset_status", bar2_name + ".reset"),
        ):
            connection = ET.SubElement(root, "connection", kind=kind, version="25.1", start=start, end=end)
            if kind == "avalon":
                for name, value in (("baseAddress", "0"), ("arbitrationPriority", "1"), ("defaultConnection", "false")):
                    ET.SubElement(connection, "parameter", name=name, value=value)

if goblindma == "1":
    for route in root.findall("connection"):
        if route.get("kind") == "avalon" and route.get("start") == "DUT.Rxm_BAR0":
            route.set("start", "goblindma_bar0.m0")
    leftover = [f'{c.get("start")} -> {c.get("end")}' for c in root.findall("connection")
                if any(c.get(a, "").startswith(("DUT.Rxm", "DUT.coreclkout", "DUT.nreset_status"))
                       and not c.get(a, "").startswith("DUT.coreclkout_hip")
                       for a in ("start", "end"))]
    if leftover:
        raise SystemExit("PLATFORM_GOBLINDMA left AVMM HIP routes: " + ", ".join(leftover))

# Match the installed vendor ep_g2x1.qsys: exported interfaces precede modules.
# Putting them after modules produces a schema/corrupt-input warning in 25.1,
# even though generation continues. Preserve order within each section.
system_sections = {"interface": [], "module": [], "connection": [],
                   "interconnectRequirement": []}
prefix = []
body_started = False
for child in list(root):
    if child.tag in system_sections:
        body_started = True
        system_sections[child.tag].append(child)
    elif body_started:
        raise SystemExit(f"Unexpected Qsys system-body element {child.tag!r}")
    else:
        prefix.append(child)
root[:] = prefix + [child for name in system_sections
                    for child in system_sections[name]]
tree.write(path, encoding="UTF-8", xml_declaration=True)
