"""Optional interoperability tests against a trusted local PrismPulse IPC module.
Set PRISM_IPC_SOURCE to the extracted prism/ipc.py file to enable.
No copy of that project's source is shipped in this repository.
"""
import importlib.util
import os
import unittest
from bridge.prismpulse import PrismPulse
from bridge.capabilities import make_registry

SOURCE = os.environ.get("PRISM_IPC_SOURCE")
if SOURCE:
    spec = importlib.util.spec_from_file_location("prism_ipc_source", SOURCE)
    ipc = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ipc)


@unittest.skipUnless(SOURCE, "provide trusted PrismPulse IPC source to test interoperability")
class Contract(unittest.TestCase):
    def setUp(self):
        self.b = ipc.Bridge()
        self.b.smoothing = 0
        self.port = self.b.start(0, spatial=True)[1]
        self.p = PrismPulse(self.port, self.b.token, ["drive"])

    def tearDown(self):
        self.b.stop()

    def test_hello(self):
        self.assertEqual(self.p.hello({})["reply"]["protocol"], 1)

    def test_publish(self):
        self.assertEqual(self.p.publish({"values": {"drive": .42}})["status"], "ok")
        self.assertEqual(self.b.sample(), {"ipc.drive": .42})

    def test_telemetry(self):
        self.b.feedback({"visual": {"luma": .3}})
        self.assertEqual(self.p.telemetry({})["reply"]["sample"]["visual"]["luma"], .3)

    def test_invalid(self):
        for values in [{"other": .5}, {"drive": True}, {"drive": float("nan")}, {"drive": 2}]:
            with self.assertRaises(ValueError):
                self.p.publish({"values": values})
        self.assertEqual(self.b.sample(), {})

    def test_disconnect(self):
        self.b.stop()
        self.assertEqual(self.p.telemetry({})["status"], "unavailable")
        self.assertEqual(self.p.publish({"values": {"drive": .5}})["status"], "uncertain")

    def test_auth(self):
        self.assertEqual(PrismPulse(self.port, "a"*24).hello({})["status"], "rejected")

    def test_registry(self):
        r = make_registry()
        self.p.register(r)
        self.assertEqual(r.invoke("prism.hello", {})["status"], "ok")
        self.assertEqual(r.invoke("math.add", {"a": 2, "b": 3}), 5)

    def test_readonly(self):
        r = make_registry()
        PrismPulse(self.port, self.b.token).register(r)
        self.assertNotIn("prism.publish", [e["name"] for e in r.catalog()])
