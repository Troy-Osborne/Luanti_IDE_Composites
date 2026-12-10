"""Opt-in durable named mailboxes for trusted local clients.
The broker never interprets payloads as commands or connects to submitted URLs.
One logical world consumer per route. Pure processing may be repeated; completion
is immutable and idempotent, and output acknowledgement is explicit.
"""
import json
import re
import sqlite3

MAX_RECORDS = 256
MAX_PAYLOAD = 8192
NAME = re.compile(r"[A-Za-z0-9_.-]{1,64}\Z")


def name(value):
    if not isinstance(value, str) or not NAME.fullmatch(value):
        raise ValueError("invalid name")
    return value


def payload(value):
    if not isinstance(value, str) or len(value.encode("utf-8")) > MAX_PAYLOAD:
        raise ValueError("invalid payload size")
    def reject(_):
        raise ValueError("nonfinite JSON")
    def number(s):
        n = float(s)
        if not (-1e100 <= n <= 1e100):
            raise ValueError("number out of bounds")
        return n
    json.loads(value, parse_constant=reject, parse_float=number, parse_int=number)
    return value


class Mailbox:
    def __init__(self, path):
        self.db = sqlite3.connect(path, timeout=3, check_same_thread=False)
        self.db.row_factory = sqlite3.Row
        self.db.execute("PRAGMA journal_mode=WAL")
        self.db.execute("PRAGMA synchronous=FULL")
        self.db.execute("""CREATE TABLE IF NOT EXISTS packets (
            seq INTEGER PRIMARY KEY, id TEXT UNIQUE NOT NULL,
            route TEXT NOT NULL, destination TEXT NOT NULL, payload TEXT NOT NULL,
            outcome TEXT, result TEXT, trace TEXT, ack INTEGER NOT NULL DEFAULT 0
        )""")
        self.db.commit()

    def close(self):
        self.db.close()

    def _row(self, id):
        return self.db.execute("SELECT * FROM packets WHERE id=?", (id,)).fetchone()

    @staticmethod
    def _public(r):
        if r is None:
            return {"available": False}
        return {"available": True, "id": r["id"], "route": r["route"],
                "destination": r["destination"], "payload": r["payload"],
                "state": "acknowledged" if r["ack"] else ("completed" if r["outcome"] else "pending"),
                "outcome": r["outcome"], "result": r["result"], "trace": r["trace"]}

    def submit(self, a):
        id, route, destination = (name(a.get(k)) for k in ("id", "route", "destination"))
        body = payload(a.get("payload"))
        with self.db:
            old = self._row(id)
            if old:
                if (old["route"], old["destination"], old["payload"]) != (route, destination, body):
                    raise ValueError("id conflict")
                return self._public(old)
            if self.db.execute("SELECT count(*) FROM packets").fetchone()[0] >= MAX_RECORDS:
                raise ValueError("mailbox capacity; operator must archive acknowledged records")
            self.db.execute("INSERT INTO packets(id,route,destination,payload) VALUES(?,?,?,?)",
                            (id, route, destination, body))
            return self._public(self._row(id))

    def pull(self, a):
        route = name(a.get("route"))
        return self._public(self.db.execute(
            "SELECT * FROM packets WHERE route=? AND outcome IS NULL ORDER BY seq LIMIT 1", (route,)).fetchone())

    def complete(self, a):
        id, route = name(a.get("id")), name(a.get("route"))
        outcome = a.get("outcome")
        if outcome not in ("processed", "rejected"):
            raise ValueError("invalid outcome")
        result = payload(a.get("result"))
        trace = a.get("trace")
        if not isinstance(trace, str) or len(trace) > 256 or not re.fullmatch(r"[A-Za-z0-9_.:>-]+", trace):
            raise ValueError("invalid trace")
        with self.db:
            r = self._row(id)
            if not r or r["route"] != route:
                raise ValueError("unknown packet or route")
            if r["outcome"] is not None:
                if (r["outcome"], r["result"], r["trace"]) != (outcome, result, trace):
                    raise ValueError("completion conflict")
            else:
                self.db.execute("UPDATE packets SET outcome=?,result=?,trace=? WHERE id=?",
                                (outcome, result, trace, id))
            return self._public(self._row(id))

    def receive(self, a):
        destination = name(a.get("destination"))
        return self._public(self.db.execute(
            "SELECT * FROM packets WHERE destination=? AND outcome IS NOT NULL AND ack=0 ORDER BY seq LIMIT 1",
            (destination,)).fetchone())

    def ack(self, a):
        id, destination = name(a.get("id")), name(a.get("destination"))
        with self.db:
            r = self._row(id)
            if not r or r["destination"] != destination or not r["outcome"]:
                raise ValueError("no completed output for destination")
            self.db.execute("UPDATE packets SET ack=1 WHERE id=?", (id,))
            return self._public(self._row(id))

    def status(self, a):
        return self._public(self._row(name(a.get("id"))))

    def register(self, registry):
        examples = {
            "submit": {"id": "demo-1", "route": "laboratory", "destination": "client", "payload": '{"kind":"integer","value":4}'},
            "pull": {"route": "laboratory"},
            "complete": {"id": "demo-1", "route": "laboratory", "outcome": "processed", "result": "5", "trace": "increment"},
            "receive": {"destination": "client"},
            "ack": {"id": "demo-1", "destination": "client"},
            "status": {"id": "demo-1"},
        }
        for op, example in examples.items():
            registry.register("mailbox." + op, "Object mailbox: " + op, example, getattr(self, op),
                              mode="read" if op in ("pull", "receive", "status") else "effect")
