#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
if [[ ${PCIE_GEN3:-0} != 0 ]]; then
    die 'This legacy PCIe build flow does not implement a native Gen3 configuration. Gen3 x8 needs the Stratix V 256-bit HIP, Gen3 reconfiguration driver and AEQ.'
fi
need qsys-generate
need quartus_sh

pio_status_mode=0
lane_mask=x1
pcie_gen2=${PCIE_GEN2:-0}
[[ $pcie_gen2 == 0 || $pcie_gen2 == 1 ]] || die 'PCIE_GEN2 must be 0 or 1'
if [[ ${PCIE_IDT_TRACE:-0} == 1 ]]; then
    lane_group=1
    pio_status_mode=3
    lane_mask=x8
    project_qsf="$REPO/hardware/pcie_x1_bringup/project/pcie_x8_pcie1_idt_trace.qsf"
    compile_revision=pcie_x8_pcie1_idt_trace
    shim_source=${SV_SECOND_PCIE_HIP_SHIM:-}  # community preload_me.c; see DEPENDENCIES.md
elif [[ ${PCIE_IDT_READ:-0} == 1 ]]; then
    lane_group=1
    pio_status_mode=2
    lane_mask=x8
    project_qsf="$REPO/hardware/pcie_x1_bringup/project/pcie_x8_pcie1_idt_read.qsf"
    compile_revision=pcie_x8_pcie1_idt_read
    shim_source=${SV_SECOND_PCIE_HIP_SHIM:-}  # community preload_me.c; see DEPENDENCIES.md
elif [[ ${PCIE_I2C_SENSE:-0} == 1 ]]; then
    lane_group=1
    pio_status_mode=1
    lane_mask=x8
    project_qsf="$REPO/hardware/pcie_x1_bringup/project/pcie_x8_pcie1_i2c_sense.qsf"
    compile_revision=pcie_x8_pcie1_i2c_sense
    shim_source=${SV_SECOND_PCIE_HIP_SHIM:-}  # community preload_me.c; see DEPENDENCIES.md
elif [[ ${PCIE_INVENTORY:-0} == 1 ]]; then
    lane_group=1
    pio_status_mode=4
    lane_mask=${PCIE_LANE_MASK:-x8}
    case "$lane_mask" in
      x1|x8) ;;
      *) die 'PCIE_LANE_MASK must be x1 or x8 for the inventory target' ;;
    esac
    project_qsf="$REPO/hardware/board_inventory/project/pcie1_inventory.qsf"
    compile_revision=pcie1_inventory
    shim_source=${SV_SECOND_PCIE_HIP_SHIM:-}  # community preload_me.c; see DEPENDENCIES.md
elif [[ ${PCIE_PROBE:-0} == 1 ]]; then
    # Minimal endpoint plus a JTAG sources/probes block for startup diagnosis.
    # PCIE_LANE_GROUP=2 targets the full-slot HIP (X0, AV38 group) with
    # the transceiver settings from manual/05-pcie.md; it needs no second-HIP shim.
    lane_mask=x8
    if [[ ${PCIE_LANE_GROUP:-1} == 2 ]]; then
        lane_group=2
        project_qsf="$REPO/hardware/pcie_x1_bringup/project/pcie2_probe.qsf"
        compile_revision=pcie2_probe
    else
        lane_group=1
        project_qsf="$REPO/hardware/pcie_x1_bringup/project/pcie1_probe.qsf"
        compile_revision=pcie1_probe
        shim_source=${SV_SECOND_PCIE_HIP_SHIM:-}  # community preload_me.c; see DEPENDENCIES.md
    fi
elif [[ ${PCIE_MINIMAL:-0} == 1 ]]; then
    # Same as PCIE_X8_PCIE1 except the top uses Intel's documented test_in.
    lane_group=1
    lane_mask=x8
    project_qsf="$REPO/hardware/pcie_x1_bringup/project/pcie1_minimal.qsf"
    compile_revision=pcie1_minimal
    shim_source=${SV_SECOND_PCIE_HIP_SHIM:-}  # community preload_me.c; see DEPENDENCIES.md
elif [[ ${PCIE_X8_PCIE1:-0} == 1 ]]; then
    lane_group=1
    lane_mask=x8
    project_qsf="$REPO/hardware/pcie_x1_bringup/project/pcie_x8_pcie1.qsf"
    compile_revision=pcie_x8_pcie1
    shim_source=${SV_SECOND_PCIE_HIP_SHIM:-}  # community preload_me.c; see DEPENDENCIES.md
elif [[ ${PCIE_DUAL_PROBE:-0} == 1 ]]; then
    lane_group=1
    pio_status_mode=1
    lane_mask=x8
    project_qsf="$REPO/hardware/pcie_x1_bringup/project/pcie_x1_dual_probe.qsf"
    compile_revision=pcie_x1_dual_probe
    shim_source=${SV_SECOND_PCIE_HIP_SHIM:-}  # community preload_me.c; see DEPENDENCIES.md
elif [[ ${PCIE_DUAL:-0} == 1 ]]; then
    lane_group=1
    project_qsf="$REPO/hardware/pcie_x1_bringup/project/pcie_x1_dual.qsf"
    compile_revision=pcie_x1_dual
    shim_source=${SV_SECOND_PCIE_HIP_SHIM:-}  # community preload_me.c; see DEPENDENCIES.md
else
    lane_group=${PCIE_LANE_GROUP:-2}
    case "$lane_group" in
      1)
        project_qsf="$REPO/hardware/pcie_x1_bringup/project/pcie_x1_pcie1.qsf"
        compile_revision=pcie_x1_pcie1
        shim_source=${SV_SECOND_PCIE_HIP_SHIM:-}  # community preload_me.c; see DEPENDENCIES.md
        ;;
      2)
        project_qsf="$REPO/hardware/pcie_x1_bringup/project/pcie_x1.qsf"
        compile_revision=pcie_x1
        ;;
      *) die 'PCIE_LANE_GROUP must be 1 or 2' ;;
    esac
fi

ipmake="$QUARTUS_ROOTDIR/sopc_builder/bin/ip-make-ipx"
[[ -x "$ipmake" ]] || die "Missing Quartus tool: $ipmake"

build=$(build_dir pcie-x1)
quartus_ip="$QUARTUS_ROOTDIR/../ip/altera"
pcie_ip="$quartus_ip/altera_pcie"
sv_ip="$pcie_ip/altera_pcie_sv_hip_avmm"
avgz_ip="$pcie_ip/altera_pcie_avgz_hip_avmm"
local_ip="$build/ip_cores/altera_pcie_sv_hip_avmm"
mkdir -p "$local_ip" "$build/ip_cores" "$build/quartus"

# Quartus 25.1 ships the Stratix V HDL/Tcl but omits its Qsys component wrapper.
# Reuse the installed Arria V GZ wrapper in this build directory only, changing
# its advertised component name/family to the matching installed Stratix V IP.
for f in altera_pci_express.sdc altpcie_sv_hip_avmm_hwtcl.v \
         pcie_parameters_validation.tcl pcie_sv_avmm_parameters.tcl \
         pcie_sv_avmm_port.tcl; do
    cp "$sv_ip/$f" "$local_ip/$f"
done
python3 - "$avgz_ip/altera_pcie_avgz_hip_avmm_hw.tcl" \
          "$local_ip/altera_pcie_sv_hip_avmm_hw.tcl" <<'PY'
from pathlib import Path
import sys

source, destination = map(Path, sys.argv[1:])
s = source.read_text()
s = s.replace("altera_pcie_avgz_hip_avmm", "altera_pcie_sv_hip_avmm")
s = s.replace("Avalon-MM Arria V GZ Hard IP", "Avalon-MM Stratix V Hard IP")
s = s.replace('{"Arria V GZ"}', '{"Stratix V"}')
destination.write_text(s)
PY

# Let Qsys index the installed companion components without editing Quartus.
ln -s "$pcie_ip/altera_pcie_av_hip_avmm" "$build/ip_cores/altera_pcie_av_hip_avmm"
ln -s "$pcie_ip/altera_pcie_hip_ast_ed" "$build/ip_cores/altera_pcie_hip_ast_ed"
ln -s "$pcie_ip/altera_pcie_sv_hip_ast" "$build/ip_cores/altera_pcie_sv_hip_ast"
ln -s "$quartus_ip/altera_xcvr_generic" "$build/altera_xcvr_generic"
ln -s "$quartus_ip/alt_xcvr_reconfig" "$build/alt_xcvr_reconfig"
"$ipmake" --source-directory="$build/ip_cores" \
    --output="$build/ip_cores/components.ipx" --thorough-descent \
    > "$build/ip-make-ipx.log" 2>&1

# Start from Altera's installed Gen1 x1 endpoint example, upgrade the declared
# component versions to 25.1, and use a nonzero test identity (Altera 1172:0001).
python3 - "$sv_ip/example_designs/ep_g1x1.qsys" "$build/pcie_x1.qsys" "$pio_status_mode" "$lane_mask" "$pcie_gen2" <<'PY'
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

source, destination = map(Path, sys.argv[1:3])
pio_status_mode = int(sys.argv[3])
lane_mask = sys.argv[4]
pcie_gen2 = bool(int(sys.argv[5]))
rate_mode = ("Gen2 (5.0 Gbps)" if pcie_gen2 else
             "Gen1 (2.5 Gbps)")
text = source.read_text()
text = text.replace('version="16.0"', 'version="25.1"')
root = ET.fromstring(text)
values = {
    "vendor_id_hwtcl": "4466",
    "device_id_hwtcl": "1",
    # Linux may fail to claim BAR resources after a hot rescan when the
    # endpoint advertises class code 0x000000. Use the defined "unclassified"
    # base class so the endpoint is handled consistently after volatile JTAG
    # reconfiguration and PCI rescan.
    "class_code_hwtcl": "16711680",  # 0xff0000
    "subsystem_vendor_id_hwtcl": "4466",
    "subsystem_device_id_hwtcl": "1",
    # Use a 32-bit non-prefetchable BAR0 for either the LED or status PIO.
    # Qsys derives a 16-byte aperture for the PIO's four Avalon register words.
    "bar0_type_hwtcl": "2",
    # The lane-vector diagnostic and PCIe1 x8 PIO test require a full-width HIP.
    "lane_mask_hwtcl": lane_mask,
}
for parameter in root.iter("parameter"):
    if parameter.get("name") in values:
        parameter.set("value", values[parameter.get("name")])
# Configure the endpoint itself and its PCIe reconfiguration helper to the
# same maximum rate. An x8 HIP can negotiate a narrower physical link.
for module in root.findall("module"):
    name = module.get("name")
    if name in ("DUT", "pcie_reconfig_driver_0"):
        for parameter in module.findall("parameter"):
            if parameter.get("name") == "gen123_lane_rate_mode_hwtcl":
                parameter.set("value", rate_mode)
    if name == "DUT" and lane_mask == "x8":
        for parameter in module.findall("parameter"):
            if parameter.get("name") == "avmm_width_hwtcl":
                parameter.set("value", "128")
if lane_mask == "x8":
    # The Gen1/2 x8 reference uses ten transceiver-controller interfaces and
    # eight PCIe-driver interfaces. The driver's count is not the HIP count.
    for module in root.findall("module"):
        if module.get("name") in ("alt_xcvr_reconfig_0", "pcie_reconfig_driver_0"):
            for parameter in module.findall("parameter"):
                if parameter.get("name") == "number_of_reconfig_interfaces":
                    is_pcie_driver = module.get("name") == "pcie_reconfig_driver_0"
                    count = 8 if is_pcie_driver else 10
                    parameter.set("value", str(count))
# Replace the vendor scratch RAM at BAR0 with the LED output or diagnostic
# status input, depending on the selected top-level probe.
for connection in list(root.findall("connection")):
    if connection.get("start") == "DUT.Rxm_BAR0":
        root.remove(connection)
modules = [child for child in root if child.tag == "module"]
insert_at = list(root).index(modules[-1]) + 1
pio = ET.Element("module", name="bar0_led_pio", kind="altera_avalon_pio",
                 version="25.1", enabled="1")
for name, value in {
    "bitClearingEdgeCapReg": "false", "bitModifyingOutReg": "false",
    "captureEdge": "false", "clockRate": "125000000",
    "direction": "Input" if pio_status_mode else "Output",
    "edgeType": "RISING", "generateIRQ": "false",
    "irqType": "LEVEL", "resetValue": "0", "simDoTestBenchWiring": "false",
    "simDrivenValue": "0", "width": "32" if pio_status_mode else "1",
}.items():
    ET.SubElement(pio, "parameter", name=name, value=value)
root.insert(insert_at, pio)
interface = ET.Element("interface", name="bar0_status" if pio_status_mode else "bar0_led",
                       internal="bar0_led_pio.external_connection",
                       type="conduit", dir="end")
first_module = next(child for child in root if child.tag == "module")
root.insert(list(root).index(first_module), interface)
status_interface = ET.Element("interface", name="hip_status",
                              internal="DUT.hip_status",
                              type="conduit", dir="end")
root.insert(list(root).index(first_module), status_interface)
if pio_status_mode in (2, 3, 4):
    clock_interface = ET.Element("interface", name="idt_ctrl_clk",
                                 internal="DUT.coreclkout", type="clock", dir="start")
    root.insert(list(root).index(first_module), clock_interface)
first_requirement = next((child for child in root if child.tag == "interconnectRequirement"), None)
insert_at = list(root).index(first_requirement) if first_requirement is not None else len(root)
pio_bar = "DUT.Rxm_BAR2" if pio_status_mode in (2, 3, 4) else "DUT.Rxm_BAR0"
pio_base = "0x00006000" if pio_status_mode in (2, 3, 4) else "0x00000000"
for element in (
    ET.Element("connection", kind="avalon", version="25.1",
               start=pio_bar, end="bar0_led_pio.s1"),
    ET.Element("connection", kind="clock", version="25.1",
               start="DUT.coreclkout", end="bar0_led_pio.clk"),
    ET.Element("connection", kind="reset", version="25.1",
               start="DUT.nreset_status", end="bar0_led_pio.reset"),
):
    if element.get("kind") == "avalon":
        ET.SubElement(element, "parameter", name="arbitrationPriority", value="1")
        ET.SubElement(element, "parameter", name="baseAddress", value=pio_base)
        ET.SubElement(element, "parameter", name="defaultConnection", value="false")
    root.insert(insert_at, element)
    insert_at += 1
if pio_status_mode in (2, 3):
    launch = ET.Element("module", name="bar0_i2c_start_pio", kind="altera_avalon_pio",
                        version="25.1", enabled="1")
    for name, value in {
        "bitClearingEdgeCapReg": "false", "bitModifyingOutReg": "false",
        "captureEdge": "false", "clockRate": "125000000",
        "direction": "Output", "edgeType": "RISING", "generateIRQ": "false",
        "irqType": "LEVEL", "resetValue": "0", "simDoTestBenchWiring": "false",
        "simDrivenValue": "0", "width": "3" if pio_status_mode == 4 else "1",
    }.items():
        ET.SubElement(launch, "parameter", name=name, value=value)
    root.insert(list(root).index(modules[-1]) + 2, launch)
    root.insert(list(root).index(first_module), ET.Element(
        "interface", name="bar0_i2c_start",
        internal="bar0_i2c_start_pio.external_connection", type="conduit", dir="end"))
    launch_connection = ET.Element("connection", kind="avalon", version="25.1",
                                   start="DUT.Rxm_BAR2", end="bar0_i2c_start_pio.s1")
    for name, value in {
        "arbitrationPriority": "1", "baseAddress": "0x00006010",
        "defaultConnection": "false",
    }.items():
        ET.SubElement(launch_connection, "parameter", name=name, value=value)
    root.insert(insert_at, launch_connection)
    root.insert(insert_at + 1, ET.Element("connection", kind="clock", version="25.1",
                                         start="DUT.coreclkout", end="bar0_i2c_start_pio.clk"))
    root.insert(insert_at + 2, ET.Element("connection", kind="reset", version="25.1",
                                         start="DUT.nreset_status", end="bar0_i2c_start_pio.reset"))
    response = ET.Element("module", name="bar0_response_pio", kind="altera_avalon_pio",
                          version="25.1", enabled="1")
    for name, value in {
        "bitClearingEdgeCapReg": "false", "bitModifyingOutReg": "false",
        "captureEdge": "false", "clockRate": "125000000",
        "direction": "Output", "edgeType": "RISING", "generateIRQ": "false",
        "irqType": "LEVEL", "resetValue": "0", "simDoTestBenchWiring": "false",
        "simDrivenValue": "0", "width": "1",
    }.items():
        ET.SubElement(response, "parameter", name=name, value=value)
    root.insert(list(root).index(first_requirement), response)
    root.insert(list(root).index(first_module), ET.Element(
        "interface", name="bar0_response",
        internal="bar0_response_pio.external_connection", type="conduit", dir="end"))
    response_connection = ET.Element("connection", kind="avalon", version="25.1",
                                     start="DUT.Rxm_BAR0", end="bar0_response_pio.s1")
    for name, value in {
        "arbitrationPriority": "1", "baseAddress": "0x00000000",
        "defaultConnection": "false",
    }.items():
        ET.SubElement(response_connection, "parameter", name=name, value=value)
    first_requirement = next(child for child in root if child.tag == "interconnectRequirement")
    root.insert(list(root).index(first_requirement), response_connection)
    root.insert(list(root).index(first_requirement), ET.Element(
        "connection", kind="clock", version="25.1",
        start="DUT.coreclkout", end="bar0_response_pio.clk"))
    root.insert(list(root).index(first_requirement), ET.Element(
        "connection", kind="reset", version="25.1",
        start="DUT.nreset_status", end="bar0_response_pio.reset"))
if pio_status_mode == 3:
    def add_trace_pio(name, direction, width, base):
        pio = ET.Element("module", name=name, kind="altera_avalon_pio",
                         version="25.1", enabled="1")
        for key, value in {
            "bitClearingEdgeCapReg": "false", "bitModifyingOutReg": "false",
            "captureEdge": "false", "clockRate": "125000000",
            "direction": direction, "edgeType": "RISING", "generateIRQ": "false",
            "irqType": "LEVEL", "resetValue": "0", "simDoTestBenchWiring": "false",
            "simDrivenValue": "0", "width": str(width),
        }.items():
            ET.SubElement(pio, "parameter", name=key, value=value)
        root.insert(list(root).index(modules[-1]) + 1, pio)
        root.insert(list(root).index(first_module), ET.Element(
            "interface", name=name.removesuffix("_pio"),
            internal=f"{name}.external_connection", type="conduit", dir="end"))
        connection = ET.Element("connection", kind="avalon", version="25.1",
                                start="DUT.Rxm_BAR2", end=f"{name}.s1")
        for key, value in {"arbitrationPriority": "1", "baseAddress": base,
                           "defaultConnection": "false"}.items():
            ET.SubElement(connection, "parameter", name=key, value=value)
        root.insert(insert_at, connection)
        root.insert(insert_at + 1, ET.Element(
            "connection", kind="clock", version="25.1",
            start="DUT.coreclkout", end=f"{name}.clk"))
        root.insert(insert_at + 2, ET.Element(
            "connection", kind="reset", version="25.1",
            start="DUT.nreset_status", end=f"{name}.reset"))

    add_trace_pio("trace_index_pio", "Output", 10, "0x00006020")
    add_trace_pio("trace_data_pio", "Input", 2, "0x00006030")
    add_trace_pio("trace_count_pio", "Input", 11, "0x00006040")
if pio_status_mode == 4:
    # Avalon PIO exposes its data register at its base address; each snapshot
    # word therefore gets a separate read-only PIO on a 16-byte boundary.
    for index in range(1, 8):
        name = f"inventory_word_{index}_pio"
        pio = ET.Element("module", name=name, kind="altera_avalon_pio",
                         version="25.1", enabled="1")
        for key, value in {
            "bitClearingEdgeCapReg": "false", "bitModifyingOutReg": "false",
            "captureEdge": "false", "clockRate": "125000000",
            "direction": "Input", "edgeType": "RISING", "generateIRQ": "false",
            "irqType": "LEVEL", "resetValue": "0", "simDoTestBenchWiring": "false",
            "simDrivenValue": "0", "width": "32",
        }.items():
            ET.SubElement(pio, "parameter", name=key, value=value)
        root.insert(list(root).index(modules[-1]) + index, pio)
        root.insert(list(root).index(first_module), ET.Element(
            "interface", name=f"inventory_word_{index}",
            internal=f"{name}.external_connection", type="conduit", dir="end"))
        connection = ET.Element("connection", kind="avalon", version="25.1",
                                start="DUT.Rxm_BAR2", end=f"{name}.s1")
        for key, value in {
            "arbitrationPriority": "1", "baseAddress": f"0x{0x6000 + index * 0x10:08x}",
            "defaultConnection": "false",
        }.items():
            ET.SubElement(connection, "parameter", name=key, value=value)
        root.insert(insert_at, connection)
        root.insert(insert_at + 1, ET.Element(
            "connection", kind="clock", version="25.1",
            start="DUT.coreclkout", end=f"{name}.clk"))
        root.insert(insert_at + 2, ET.Element(
            "connection", kind="reset", version="25.1",
            start="DUT.nreset_status", end=f"{name}.reset"))
        insert_at += 3
root.set("name", "$${FILENAME}")
ET.ElementTree(root).write(destination, encoding="UTF-8", xml_declaration=True)
PY

qsys-generate "$build/pcie_x1.qsys" --synthesis=VERILOG \
    --output-directory="$build/qsys_generated" \
    --search-path="$build/ip_cores,$" \
    > "$build/qsys-generate.log" 2>&1

# Qsys exports the HIP conduit as top-level ports but does not alias those
# ports to the already-connected reconfiguration-driver wires. Preserve the
# existing reconfiguration connection and explicitly fan out the three status
# signals used by the board-level diagnostic.
python3 - "$build/qsys_generated/synthesis/pcie_x1.v" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
marker = "endmodule"
aliases = """
\tassign hip_status_ltssmstate = dut_hip_status_ltssmstate;
\tassign hip_status_lane_act = dut_hip_status_lane_act;
\tassign hip_status_dlup = dut_hip_status_dlup;
"""
if text.count(marker) != 1:
    raise SystemExit(f"expected one module terminator in {path}")
if "assign hip_status_ltssmstate" not in text:
    path.write_text(text.replace(marker, aliases + marker))
PY

python3 "$REPO/scripts/patch-pcie-rx-lock.py" "$build"
if [[ ${PCIE_PROBE:-0} == 1 ]]; then
    python3 "$REPO/scripts/patch-pcie-diag.py" "$build"
fi

# Generation-only mode lets composite projects reuse the exact PCIe Qsys build
# without compiling this endpoint as a standalone board image.
if [[ ${PCIE_GENERATE_ONLY:-0} == 1 ]]; then
    printf 'PCIe Qsys generation complete: %s\n' "$build"
    exit 0
fi

cp "$project_qsf" "$build/quartus/$compile_revision.qsf"
cat > "$build/quartus/pcie_x1.qpf" <<'EOF'
QUARTUS_VERSION = "25.1"
EOF
printf 'PROJECT_REVISION = "%s"\n' "$compile_revision" >> "$build/quartus/pcie_x1.qpf"
if [[ -n ${PCIE_STP_FILE:-} ]]; then
    need quartus_stp
    stp_file=$(realpath -e -- "$PCIE_STP_FILE")
    [[ -f "$stp_file" ]] || die "Missing Signal Tap file: $stp_file"
    quartus_stp "$build/quartus/pcie_x1" -c "$compile_revision" \
        --enable "--stp_file=$stp_file" \
        > "$build/quartus/signaltap-enable.log" 2>&1 \
        || die "Quartus could not enable Signal Tap file: $stp_file"
fi
if [[ -n ${PCIE_FITTER_SEED:-} ]]; then
    [[ $PCIE_FITTER_SEED =~ ^[1-9][0-9]*$ ]] || die 'PCIE_FITTER_SEED must be a positive integer'
    printf 'set_global_assignment -name SEED %s\n' "$PCIE_FITTER_SEED" \
        >> "$build/quartus/$compile_revision.qsf"
fi

if [[ "$lane_group" == 1 ]]; then
    # Hard IP X202 (lane group 1) needs the community second-HIP placement shim
    # at fit time only. Set SV_SECOND_PCIE_HIP_SHIM to its preload_me.c.
    need gcc
    [[ -s "$shim_source" ]] || die "Hard IP X202 compile needs SV_SECOND_PCIE_HIP_SHIM (community preload_me.c); see DEPENDENCIES.md"
    gcc -shared -o "$build/preload_me.so" -fPIC "$shim_source"
    LD_PRELOAD="$build/preload_me.so" \
        quartus_sh --flow compile "$build/quartus/pcie_x1" -c "$compile_revision" \
        2>&1 | tee "$build/quartus/compile.log"
else
    quartus_sh --flow compile "$build/quartus/pcie_x1" -c "$compile_revision" \
        2>&1 | tee "$build/quartus/compile.log"
fi
sof="$build/quartus/$compile_revision.sof"
[[ -s "$sof" ]] || die "Quartus did not produce $sof"
sha256sum "$sof"
printf '\nBuild directory: %s\nSOF: %s\n' "$build" "$sof"
printf 'This target builds only; it never programs hardware.\n'
