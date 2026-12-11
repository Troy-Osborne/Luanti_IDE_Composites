import json
import sqlite3
import tempfile
import threading
import unittest
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from bridge.evidence_vps import EvidenceStore
from bridge.server import make_server

PUBLISHER = "TestPublisherToken12345"
READER = "TestReaderToken123456"


def report():
    p = {"x": 0, "y": 0, "z": 2}
    return {"schema": "slf.hq_archive/1", "available": True, "headquarters": "m3",
            "retained": 1, "complete": 1, "failed": 0, "cancelled": 0, "evicted_worldwide": 0,
            "reports": [{"id": "task1", "hq": "m3", "body": "m1", "offer": "survey-alpha",
                         "status": "complete", "reason": "target_reached", "steps": 4, "revision": 4,
                         "bid": 4, "yaw": 0, "position": p.copy(), "goal": p.copy(), "samples": []}]}


class EvidenceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name) / "reports.sqlite3"
        self.store = EvidenceStore(self.path, "windows-test", limit=3)

    def test_restart_duplicate_and_retention(self):
        self.assertFalse(self.store.latest({})["available"])
        first = self.store.publish({"report": report()})
        other = EvidenceStore(self.path, "windows-test", limit=3)
        self.assertEqual(other.publish({"report": report()}), first)
        for i in range(2, 6):
            r = report()
            r["reports"][0]["id"] = "task%d" % i
            self.assertEqual(other.publish({"report": r})["sequence"], i)
        latest = self.store.latest({})
        self.assertEqual(latest["sequence"], 5)
        self.assertEqual(latest["retained_snapshots"], 3)
        self.assertEqual(latest["source"], "windows-test")
        self.assertEqual(latest["report"]["reports"][0]["id"], "task5")

    def test_invalid_and_source_mismatch(self):
        ack = self.store.publish({"report": report()})
        bad = report()
        bad["reports"][0]["goal"]["z"] = 8
        with self.assertRaises(ValueError):
            self.store.publish({"report": bad})
        with self.assertRaises(ValueError):
            EvidenceStore(self.path, "different", limit=3)
        with self.assertRaises(ValueError):
            EvidenceStore(self.path, "windows-test", limit=4)
        self.assertEqual(self.store.latest({})["sha256"], ack["sha256"])

    def test_digest_and_storage_failure(self):
        self.store.publish({"report": report()})
        with sqlite3.connect(self.path) as db:
            db.execute("UPDATE receipts SET digest='wrong'")
        with self.assertRaises(RuntimeError):
            self.store.latest({})
        with sqlite3.connect(self.path) as db:
            db.execute("DROP TABLE receipts")
        with self.assertRaises(RuntimeError):
            self.store.publish({"report": report()})

    def test_http_permissions_and_restart(self):
        def exercise(store, publishing):
            with make_server(PUBLISHER, store.registry(), 0, hq_reader_token=READER) as server:
                worker = threading.Thread(target=server.serve_forever)
                worker.start()
                def call(route, token, body):
                    req = Request("http://127.0.0.1:%d/v1/%s" % (server.server_port, route),
                                  data=json.dumps(body).encode(), headers={"Authorization": "Bearer " + token})
                    try:
                        with urlopen(req, timeout=3) as res:
                            return res.status, json.load(res)
                    except HTTPError as exc:
                        with exc:
                            return exc.code, json.load(exc)
                try:
                    read = {"capability": "fleet.report_latest", "args": {}}
                    write = {"capability": "fleet.report_publish", "args": {"report": report()}}
                    self.assertEqual(call("invoke", READER, write)[0], 403)
                    self.assertEqual(call("capabilities", READER, {})[0], 403)
                    self.assertEqual(call("read", READER, {"capability": "math.add"})[0], 403)
                    self.assertEqual(call("read", "wrong", read)[0], 401)
                    if publishing:
                        self.assertFalse(call("read", READER, read)[1]["result"]["available"])
                        self.assertEqual(call("invoke", PUBLISHER, write)[0], 200)
                    view = call("read", READER, read)
                    self.assertEqual(view[0], 200)
                    self.assertEqual(view[1]["result"]["report"], report())
                    self.assertEqual(view[1]["result"]["sequence"], 1)
                finally:
                    server.shutdown()
                    worker.join()
        exercise(self.store, True)
        exercise(EvidenceStore(self.path, "windows-test", limit=3), False)


if __name__ == "__main__":
    unittest.main()
