import json
import tempfile
import threading
import unittest
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from bridge.capabilities import make_registry
from bridge.server import make_server

TOKEN = "exampleTestToken123456"


class RegistryTests(unittest.TestCase):
    def test_catalog_and_math(self):
        r = make_registry()
        self.assertEqual({x["name"] for x in r.catalog()}, {"core.echo", "math.add"})
        self.assertEqual(r.invoke("math.add", {"a": 2, "b": 3}), 5)
        self.assertEqual(r.invoke("core.echo", {"data": [1, 2]}), {"data": [1, 2]})
        for name, args in [("shell", {}), ("math.add", {"a": True, "b": 1}), ("math.add", [])]:
            with self.assertRaises(ValueError):
                r.invoke(name, args)

    def test_workspace_opt_in_and_traversal(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d) / "workspace"
            root.mkdir()
            (root / "hello.txt").write_text("hello", encoding="utf-8")
            (Path(d) / "outside.txt").write_text("outside", encoding="utf-8")
            r = make_registry(root)
            self.assertEqual(r.invoke("workspace.read", {"path": "hello.txt"}), {"text": "hello"})
            self.assertEqual(r.invoke("workspace.list", {})["entries"], ["hello.txt"])
            with self.assertRaises(ValueError):
                r.invoke("workspace.read", {"path": "../outside.txt"})
            with self.assertRaises(ValueError):
                r.invoke("workspace.read", {"path": str(root / "hello.txt")})


class HTTPTests(unittest.TestCase):
    def setUp(self):
        self.server = make_server(TOKEN, make_registry(), 0)
        self.thread = threading.Thread(target=self.server.serve_forever)
        self.thread.start()

    def tearDown(self):
        self.server.shutdown()
        self.thread.join()
        self.server.server_close()

    def call(self, route, data, token=TOKEN):
        req = Request("http://127.0.0.1:%s/v1/%s" % (self.server.server_port, route),
                      data=json.dumps(data).encode(), headers={"Authorization": "Bearer " + token})
        try:
            with urlopen(req, timeout=3) as response:
                return response.status, json.load(response)
        except HTTPError as error:
            with error:
                return error.code, json.load(error)

    def test_protocol(self):
        self.assertEqual(self.call("capabilities", {}, "wrong")[0], 401)
        self.assertEqual(self.call("capabilities", {})[0], 200)
        self.assertEqual(self.call("invoke", {"capability": "math.add", "args": {"a": 4, "b": 8}}),
                         (200, {"ok": True, "result": 12}))
        self.assertEqual(self.call("invoke", {"capability": "not.allowed"})[0], 400)
        self.assertEqual(self.call("missing", {})[0], 404)

    def test_bad_token_configuration(self):
        with self.assertRaises(ValueError):
            make_server("", make_registry(), 0)


if __name__ == "__main__":
    unittest.main()
