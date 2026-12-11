#!/usr/bin/env python3
"""Verify reachable control/DMA targets and generation refusal without Quartus."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import xml.etree.ElementTree as ET

REPO = Path(__file__).resolve().parents[1]


def baseline():
    root = ET.Element("system", name="fixture")
    ET.SubElement(root, "module", name="DUT", kind="pcie_fixture")
    dma = ET.SubElement(root, "module", name="dma_0", kind="altera_avalon_dma")
    for name in ("readAddressMap", "writeAddressMap",
                 "readSlaveAddressWidthMax", "writeSlaveAddressWidthMax"):
        ET.SubElement(dma, "parameter", name=name, value="fixture")
    ET.SubElement(root, "module", name="onchip_memory", kind="memory_fixture")
    ET.SubElement(root, "interface", name="hip_status", internal="DUT.hip_status")
    for start, end in (
        ("DUT.Rxm_BAR2", "dma_0.control_port_slave"),
        ("dma_0.read_master", "DUT.Txs"),
        ("dma_0.write_master", "DUT.Txs"),
        ("dma_0.read_master", "onchip_memory.s1"),
        ("dma_0.write_master", "onchip_memory.s1"),
    ):
        connection = ET.SubElement(root, "connection", kind="avalon", start=start, end=end)
        ET.SubElement(connection, "parameter", name="baseAddress", value="0x0")
    ET.SubElement(root, "connection", kind="interrupt", start="DUT.RxmIrq", end="dma_0.irq")
    ET.SubElement(root, "interconnectRequirement", for_="fixture")
    return root


class ControlTopology(unittest.TestCase):
    def generate(self, pipeline, dma="1", root=None, qsfp="0", native="0", native_mask="0", temperature="0", packets="0"):
        fixture = tempfile.TemporaryDirectory(prefix="platform-qsys-")
        self.addCleanup(fixture.cleanup)
        path = Path(fixture.name) / "system.qsys"
        ET.ElementTree(root if root is not None else baseline()).write(path)
        original = path.read_bytes()
        result = subprocess.run(
            ["python3", str(REPO / "scripts/generate-platform-qsys.py"), str(path)],
            env={**os.environ, "PLATFORM_ALLOCATION_SERVICE": "1",
                 "PLATFORM_CONTROL_PIPELINE": pipeline, "PLATFORM_DDR_DMA_TARGET": dma,
                 "PLATFORM_QSFP_DIAGNOSTICS": qsfp, "PLATFORM_QSFP_PACKETS": packets, "PLATFORM_QSFP_NATIVE": native,
                 "PLATFORM_QSFP_NATIVE_TX_MASK": native_mask, "PLATFORM_TEMPERATURE": temperature},
            text=True, capture_output=True,
        )
        return path, original, result

    def test_packet_uses_board_reset_and_separate_capability(self):
        path, _, result = self.generate("1", dma="0", packets="1", temperature="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        root = ET.parse(path).getroot()
        service = root.find("module[@name='qsfp_packet']")
        self.assertEqual(service.get("kind"), "catapult_qsfp_packet")
        self.assertEqual(root.find("module[@name='platform_control']/parameter[@name='QSFP_PACKETS_PRESENT']").get("value"), "1")
        conns = {(c.get("kind"), c.get("start"), c.get("end")) for c in root.findall("connection")}
        self.assertIn(("reset", "native_reset_bridge.out_reset", "qsfp_packet.reset"), conns)
        self.assertIn(("clock", "native_clock_bridge.out_clk", "qsfp_packet.clock"), conns)
        self.assertIn(("avalon", "control_pipe.m0", "qsfp_packet.control"), conns)
        self.assertNotIn(("reset", "DUT.nreset_status", "qsfp_packet.reset"), conns)
        for options in ({"packets":"1"}, {"packets":"1","native":"1","temperature":"1"},
                        {"packets":"1","qsfp":"1","temperature":"1"}, {"packets":"2"}):
            path, original, result = self.generate("1", **options)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(path.read_bytes(), original)

    def test_control_boundary_preserves_dma_and_bar_addresses(self):
        for pipeline in ("0", "1"):
            for dma in ("0", "1"):
                with self.subTest(pipeline=pipeline, dma=dma):
                    path, _, result = self.generate(pipeline, dma)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    root = ET.parse(path).getroot()
                    control = next(m for m in root.findall("module")
                                   if m.get("name") == "platform_control")
                    parameters = {p.get("name"): p.get("value") for p in control}
                    self.assertEqual(parameters["DDR_DMA_SERVICE_PRESENT"], dma)
                    routes = {(c.get("start"), c.get("end")): c
                              for c in root.findall("connection") if c.get("kind") == "avalon"}
                    control_routes = [(a, b) for a, b in routes if a == "DUT.Rxm_BAR0"]
                    self.assertEqual(control_routes, [("DUT.Rxm_BAR0", "control_pipe.s0"
                                                       if pipeline == "1" else "platform_control.control")])
                    if pipeline == "1":
                        self.assertIn(("control_pipe.m0", "control_csr_pipe.s0"), routes)
                        self.assertIn(("control_csr_pipe.m0", "platform_control.control"), routes)
                        for kind, port in (("clock", "clk"), ("reset", "reset")):
                            self.assertEqual(sum(c.get("kind") == kind and
                                                 c.get("end") == "control_pipe." + port
                                                 for c in root.findall("connection")), 1)
                    self.assertIn(("bar2_pipe.m0" if pipeline == "1" else "DUT.Rxm_BAR2",
                                   "dma_0.control_port_slave"), routes)
                    for master in ("dma_0.read_master", "dma_0.write_master"):
                        self.assertIn((master, "DUT.Txs"), routes)
                        target = "ddr_dma_target.target" if dma == "1" else "onchip_memory.s1"
                        self.assertIn((master, target), routes)
                        if dma == "1":
                            params = {p.get("name"): p.get("value") for p in routes[master, target]}
                            self.assertEqual(int(params["baseAddress"], 0), 0x200000)
                    # A DMA-local target must not accidentally become a payload BAR.
                    self.assertNotIn(("DUT.Rxm_BAR2", "ddr_dma_target.target"), routes)

    def test_qsfp_service_parameter_and_export(self):
        for qsfp in ("0", "1"):
            path, _, result = self.generate("1", qsfp=qsfp)
            self.assertEqual(result.returncode, 0, result.stderr)
            root = ET.parse(path).getroot()
            control = next(m for m in root.findall("module") if m.get("name") == "platform_control")
            self.assertEqual(control.get("version"), "0.8")
            params = {p.get("name"): p.get("value") for p in control}
            self.assertEqual(params["QSFP_DIAGNOSTICS_PRESENT"], qsfp)
            self.assertEqual(sum(i.get("internal") == "platform_control.qsfp_diagnostics"
                                 for i in root.findall("interface")), 1)

    def test_native_is_separate_bar_slave_with_board_clock_reset(self):
        for pipeline in ("0", "1"):
            path, _, result = self.generate(pipeline, native="1", native_mask="0x0f")
            self.assertEqual(result.returncode, 0, result.stderr)
            root = ET.parse(path).getroot()
            routes = [c for c in root.findall("connection") if c.get("end") == "qsfp_native.control"]
            self.assertEqual(len(routes), 1)
            self.assertEqual(routes[0].get("start"), "control_pipe.m0" if pipeline == "1" else "DUT.Rxm_BAR0")
            params = {p.get("name"): p.get("value") for p in routes[0]}
            self.assertEqual(int(params["baseAddress"], 0), 0x1000)
            exports = {i.get("name"): i.get("internal") for i in root.findall("interface")}
            self.assertEqual(exports["native_clock"], "native_clock_bridge.in_clk")
            self.assertEqual(exports["native_reset"], "native_reset_bridge.in_reset")
            self.assertEqual(exports["native_pins"], "qsfp_native.pins")
            reset_routes = [c for c in root.findall("connection") if c.get("kind") == "reset" and c.get("end") == "qsfp_native.reset"]
            self.assertEqual([c.get("start") for c in reset_routes], ["native_reset_bridge.out_reset"])
            clock_routes = [c for c in root.findall("connection") if c.get("kind") == "clock" and c.get("end") == "qsfp_native.clock"]
            self.assertEqual([c.get("start") for c in clock_routes], ["native_clock_bridge.out_clk"])
            native = next(m for m in root.findall("module") if m.get("name") == "qsfp_native")
            self.assertEqual(native.find("parameter").get("value"), "15")

    def test_invalid_native_modes_preserve_input(self):
        for arguments in ({"native": "bad"}, {"native_mask": "-1"},
                          {"native_mask": "256"}, {"native_mask": "no"},
                          {"native": "1", "qsfp": "1"}):
            path, original, result = self.generate("1", **arguments)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(path.read_bytes(), original)

    def test_temperature_has_only_bar_control_and_independent_board_reset(self):
        for native, qsfp in (("0", "0"), ("1", "0"), ("0", "1")):
            path, _, result = self.generate("1", native=native, qsfp=qsfp, temperature="1")
            self.assertEqual(result.returncode, 0, result.stderr)
            root = ET.parse(path).getroot()
            routes = [c for c in root.findall("connection") if c.get("end") == "temperature.control"]
            tags = [child.tag for child in root]
            self.assertLess(max(i for i, tag in enumerate(tags) if tag == "interface"), min(i for i, tag in enumerate(tags) if tag == "module"))
            self.assertLess(max(i for i, tag in enumerate(tags) if tag == "module"), min(i for i, tag in enumerate(tags) if tag == "connection"))
            self.assertEqual(len(routes), 1)
            self.assertEqual(routes[0].get("start"), "control_pipe.m0")
            self.assertEqual({p.get("name"): p.get("value") for p in routes[0]}["baseAddress"], "0x2000")
            exports = {i.get("name"): i.get("internal") for i in root.findall("interface")}
            self.assertEqual(exports["temperature_clock"], "temperature_clock_bridge.in_clk")
            self.assertEqual(exports["temperature_reset"], "temperature_reset_bridge.in_reset")
            self.assertEqual(exports["temperature_health"], "temperature.health")
            resets = [c.get("start") for c in root.findall("connection") if c.get("kind") == "reset" and c.get("end") == "temperature.reset"]
            self.assertEqual(resets, ["temperature_reset_bridge.out_reset"])
        path, original, result = self.generate("1", temperature="invalid")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(path.read_bytes(), original)

    def test_invalid_qsfp_preserves_original_input(self):
        path, original, result = self.generate("1", qsfp="invalid")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("PLATFORM_QSFP_DIAGNOSTICS", result.stderr)
        self.assertEqual(path.read_bytes(), original)

    def test_invalid_pipeline_preserves_original_input(self):
        path, original, result = self.generate("invalid")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("PLATFORM_CONTROL_PIPELINE", result.stderr)
        self.assertEqual(path.read_bytes(), original)

    def test_duplicate_pipeline_preserves_original_input(self):
        root = baseline()
        ET.SubElement(root, "module", name="control_pipe", kind="altera_avalon_mm_bridge")
        path, original, result = self.generate("1", root=root)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("already exists", result.stderr)
        self.assertEqual(path.read_bytes(), original)

    def test_bar2_ingress_preserves_every_address_and_parameter(self):
        root = baseline()
        original_routes = {}
        endpoints = [("DUT.Cra", "0x0"), ("inventory_word_1_pio.s1", "0x6010")]
        for end, address in endpoints:
            route = ET.SubElement(root, "connection", kind="avalon", start="DUT.Rxm_BAR2", end=end)
            for name, value in (("baseAddress", address), ("arbitrationPriority", "3"),
                                ("defaultConnection", "false")):
                ET.SubElement(route, "parameter", name=name, value=value)
        for route in root.findall("connection"):
            if route.get("kind") == "avalon" and route.get("start") == "DUT.Rxm_BAR2":
                original_routes[route.get("end")] = {p.get("name"):p.get("value") for p in route}
        path, _, result = self.generate("1", root=root, packets="1", temperature="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        system = ET.parse(path).getroot()
        routed = {c.get("end"):{p.get("name"):p.get("value") for p in c}
                  for c in system.findall("connection") if c.get("kind") == "avalon"
                  and c.get("start") == "bar2_pipe.m0"}
        self.assertEqual(routed, original_routes)
        for kind, source, port in (("clock", "DUT.coreclkout", "clk"),
                                   ("reset", "DUT.nreset_status", "reset")):
            self.assertEqual(len(system.findall("connection[@kind='%s'][@start='%s'][@end='bar2_pipe.%s']"
                                                % (kind, source, port))), 1)
        self.assertEqual([c.get("end") for c in system.findall("connection")
                          if c.get("kind") == "avalon" and c.get("start") == "DUT.Rxm_BAR0"],
                         ["control_pipe.s0"])

    def test_ambiguous_bar2_pipeline_preserves_original_input(self):
        for duplicate in ("module", "route"):
            root = baseline()
            if duplicate == "module":
                ET.SubElement(root, "module", name="bar2_pipe")
            else:
                ET.SubElement(root, "connection", kind="avalon", start="DUT.Rxm_BAR2",
                              end="dma_0.control_port_slave")
            path, original, result = self.generate("1", root=root)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(path.read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
