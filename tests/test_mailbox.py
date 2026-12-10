import json
import tempfile
import threading
import unittest
from pathlib import Path
from urllib import request, error
from bridge.mailbox import Mailbox
from bridge.capabilities import make_registry
from bridge.server import make_server


class MailboxTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / "objects.sqlite"
        self.box = Mailbox(self.path)
        self.packet = {"id": "one", "route": "lab", "destination": "client", "payload": '{"kind":"integer","value":4}'}
        self.done = {"id": "one", "route": "lab", "outcome": "processed", "result": '{"kind":"integer","value":5}', "trace": "increment"}

    def tearDown(self):
        self.box.close()
        self.tmp.cleanup()

    def test_lifecycle(self):
        self.assertEqual(self.box.submit(self.packet)["state"], "pending")
        self.assertEqual(self.box.pull({"route": "lab"})["id"], "one")
        self.assertFalse(self.box.receive({"destination": "client"})["available"])
        self.assertEqual(self.box.complete(self.done)["state"], "completed")
        self.assertFalse(self.box.pull({"route": "lab"})["available"])
        self.assertEqual(self.box.receive({"destination": "client"})["result"], self.done["result"])
        self.assertEqual(self.box.ack({"id": "one", "destination": "client"})["state"], "acknowledged")
        self.assertFalse(self.box.receive({"destination": "client"})["available"])

    def test_replay_conflict(self):
        self.box.submit(self.packet)
        self.assertEqual(self.box.submit(self.packet)["id"], "one")
        with self.assertRaises(ValueError):
            self.box.submit(dict(self.packet, payload="9"))
        self.box.complete(self.done)
        self.assertEqual(self.box.complete(self.done)["result"], self.done["result"])
        with self.assertRaises(ValueError):
            self.box.complete(dict(self.done, result="8"))

    def test_route_destination(self):
        self.box.submit(self.packet)
        self.assertFalse(self.box.pull({"route": "other"})["available"])
        with self.assertRaises(ValueError):
            self.box.complete(dict(self.done, route="other"))
        self.box.complete(self.done)
        self.assertFalse(self.box.receive({"destination": "other"})["available"])
        with self.assertRaises(ValueError):
            self.box.ack({"id": "one", "destination": "other"})

    def test_restart(self):
        self.box.submit(self.packet)
        self.box.complete(self.done)
        self.box.close()
        self.box = Mailbox(self.path)
        self.assertEqual(self.box.receive({"destination": "client"})["result"], self.done["result"])

    def test_reject_payload(self):
        for p in ("NaN", "1e999", "not JSON", '"' + "x"*8193 + '"'):
            with self.assertRaises(ValueError):
                self.box.submit(dict(self.packet, payload=p))
        with self.assertRaises(ValueError):
            self.box.submit(dict(self.packet, destination="https://example.com"))

    def test_fifo(self):
        self.box.submit(self.packet)
        self.box.submit(dict(self.packet, id="two"))
        self.assertEqual(self.box.pull({"route": "lab"})["id"], "one")
        self.box.complete(self.done)
        self.assertEqual(self.box.pull({"route": "lab"})["id"], "two")

    def test_http(self):
        registry = make_registry()
        self.box.register(registry)
        token = "TestToken12345678"
        server = make_server(token, registry, 0)
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        def call(cap, args, mode="invoke", auth=token):
            req = request.Request(f"http://127.0.0.1:{server.server_port}/v1/{mode}",
                                  data=json.dumps({"capability":cap,"args":args}).encode(),
                                  headers={"Authorization":"Bearer "+auth,"Content-Type":"application/json"})
            with request.urlopen(req, timeout=3) as resp:
                return json.load(resp)["result"]
        try:
            with self.assertRaises(error.HTTPError) as e:
                call("mailbox.submit", self.packet, "read")
            self.assertEqual(e.exception.code, 403)
            with self.assertRaises(error.HTTPError) as e:
                call("mailbox.pull", {"route":"lab"}, "read", "bad")
            self.assertEqual(e.exception.code, 401)
            call("mailbox.submit", self.packet)
            self.assertEqual(call("mailbox.pull", {"route":"lab"}, "read")["id"], "one")
            call("mailbox.complete", self.done)
            self.assertEqual(call("mailbox.receive", {"destination":"client"}, "read")["result"], self.done["result"])
        finally:
            server.shutdown()
            worker.join(2)
            server.server_close()


if __name__ == "__main__":
    unittest.main()
