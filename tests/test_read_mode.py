"""Verify the host itself enforces declared read-only capability mode."""
import json
import threading
import unittest
from urllib import request, error
from bridge.capabilities import make_registry
from bridge.server import make_server


class ReadModeTests(unittest.TestCase):
    def setUp(self):
        self.effects = []
        self.registry = make_registry()
        self.registry.register("test.effect", "Effect", {}, lambda a: self.effects.append(a))
        self.token = "TestToken12345678"
        self.server = make_server(self.token, self.registry, 0)
        self.worker = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.worker.start()

    def tearDown(self):
        self.server.shutdown()
        self.worker.join(2)
        self.server.server_close()

    def post(self, path, data, token=None):
        req = request.Request(f"http://127.0.0.1:{self.server.server_port}{path}",
                              data=json.dumps(data).encode(),
                              headers={"Authorization": "Bearer " + (token or self.token),
                                       "Content-Type": "application/json"})
        try:
            with request.urlopen(req, timeout=3) as r:
                return r.status, json.load(r)
        except error.HTTPError as e:
            with e:
                return e.code, json.load(e)

    def test_catalog_declares_modes(self):
        code, payload = self.post("/v1/capabilities", {})
        self.assertEqual(code, 200)
        modes = {x["name"]: x["mode"] for x in payload["result"]}
        self.assertEqual(modes["math.add"], "read")
        self.assertEqual(modes["test.effect"], "effect")

    def test_read_allowed(self):
        code, body = self.post("/v1/read", {"capability": "math.add", "args": {"a": 2, "b": 3}})
        self.assertEqual((code, body), (200, {"ok": True, "result": 5}))

    def test_read_effect_blocked(self):
        code, _ = self.post("/v1/read", {"capability": "test.effect", "args": {}})
        self.assertEqual(code, 403)
        self.assertEqual(self.effects, [])

    def test_explicit_invoke_effect(self):
        code, _ = self.post("/v1/invoke", {"capability": "test.effect", "args": {}})
        self.assertEqual(code, 200)
        self.assertEqual(self.effects, [{}])

    def test_read_auth(self):
        code, _ = self.post("/v1/read", {"capability": "math.add", "args": {"a": 2, "b": 3}}, "invalid")
        self.assertEqual(code, 401)
