"""Dedicated durable HQ receiver; no workspace or actuator capabilities."""
import argparse
from contextlib import closing, contextmanager
import hashlib
import json
import os
import re
import sqlite3
import time
from .capabilities import Registry
from .hq_reports import validate
from .server import make_server


def canonical(report):
    return json.dumps(report, sort_keys=True, separators=(",", ":"), allow_nan=False).encode()


class EvidenceStore:
    def __init__(self, path, source, limit=128):
        if not isinstance(source, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,48}", source):
            raise ValueError("invalid source")
        if type(limit) is not int or not 1 <= limit <= 128:
            raise ValueError("invalid retention")
        self.path, self.source, self.limit = str(path), source, limit
        with self.connection() as db:
            db.execute("BEGIN IMMEDIATE")
            db.execute("CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
            db.execute("CREATE TABLE IF NOT EXISTS receipts (seq INTEGER PRIMARY KEY AUTOINCREMENT, digest TEXT NOT NULL, received INTEGER NOT NULL, report TEXT NOT NULL)")
            for key, value in (("schema", "1"), ("source", source), ("limit", str(limit))):
                db.execute("INSERT OR IGNORE INTO meta VALUES (?,?)", (key, value))
                if db.execute("SELECT value FROM meta WHERE key=?", (key,)).fetchone()[0] != value:
                    raise ValueError("database configuration mismatch: " + key)
            db.commit()

    @contextmanager
    def connection(self):
        try:
            with closing(sqlite3.connect(self.path, timeout=2)) as db:
                db.execute("PRAGMA synchronous=FULL")
                yield db
        except sqlite3.Error as exc:
            raise RuntimeError("evidence storage unavailable") from exc

    def publish(self, args):
        if set(args) != {"report"}:
            raise ValueError("expected one report")
        report = validate(args["report"])
        raw = canonical(report)
        if len(raw) > 16384:
            raise ValueError("report size limit")
        digest = hashlib.sha256(raw).hexdigest()
        with self.connection() as db:
            db.execute("BEGIN IMMEDIATE")
            last = db.execute("SELECT seq,digest,report FROM receipts ORDER BY seq DESC LIMIT 1").fetchone()
            if last and last[1] == digest:
                if last[2] != raw.decode():
                    raise RuntimeError("stored report mismatch")
                seq = last[0]
            else:
                seq = db.execute("INSERT INTO receipts(digest,received,report) VALUES (?,?,?)",
                                 (digest, int(time.time()), raw.decode())).lastrowid
                db.execute("DELETE FROM receipts WHERE seq NOT IN (SELECT seq FROM receipts ORDER BY seq DESC LIMIT ?)", (self.limit,))
            db.commit()
        return {"sequence": seq, "sha256": digest}

    def latest(self, args):
        if args != {}:
            raise ValueError("expected empty args")
        with self.connection() as db:
            db.execute("BEGIN")
            row = db.execute("SELECT seq,digest,received,report FROM receipts ORDER BY seq DESC LIMIT 1").fetchone()
            count = db.execute("SELECT COUNT(*) FROM receipts").fetchone()[0]
        out = {"schema": "slf.hq_mirror/1", "available": bool(row), "source": self.source, "retained_snapshots": count}
        if row:
            seq, digest, received, raw = row
            report = validate(json.loads(raw))
            if hashlib.sha256(canonical(report)).hexdigest() != digest:
                raise RuntimeError("stored report digest mismatch")
            out.update(sequence=seq, sha256=digest, received_unix_s=received, report=report)
        return out

    def registry(self):
        registry = Registry()
        registry.register("fleet.report_publish", "Commit a bounded HQ snapshot", {"report": {}}, self.publish, mode="effect")
        registry.register("fleet.report_latest", "Read latest committed HQ snapshot", {}, self.latest, mode="read")
        return registry


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--database", required=True)
    parser.add_argument("--source", required=True)
    parser.add_argument("--port", type=int, default=18765)
    args = parser.parse_args()
    store = EvidenceStore(args.database, args.source)
    with make_server(os.environ.get("LUANTI_IDE_TOKEN", ""), store.registry(), args.port,
                     hq_reader_token=os.environ.get("LUANTI_HQ_READER_TOKEN", "")) as server:
        print("Evidence receiver: 127.0.0.1:%d source=%s" % (server.server_port, args.source), flush=True)
        server.serve_forever()


if __name__ == "__main__":
    main()
