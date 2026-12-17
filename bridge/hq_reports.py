"""Opt-in bounded, inert snapshot mirror for a single trusted Luanti publisher."""
import hashlib
import json
import math
import re
import time


def require(condition):
    if not condition:
        raise ValueError("invalid headquarters report")


def integer(value, maximum):
    # Luanti 5.10 writes integral Lua counters as e.g. 3.0.
    return type(value) in (int, float) and 0 <= value <= maximum and value == int(value)


def name(value, maximum):
    return isinstance(value, str) and 0 < len(value) <= maximum and all(32 <= ord(c) < 127 for c in value)


def machine(value):
    return isinstance(value, str) and re.fullmatch(r"m[1-9][0-9]{0,9}", value) is not None


def number(value, maximum):
    return type(value) in (int, float) and -maximum <= value <= maximum


def vec(value):
    require(isinstance(value, dict) and set(value) == {"x", "y", "z"})
    require(all(number(v, 30000) for v in value.values()))
    return dict(value)


def array(value, limit):
    # Luanti may encode an empty Lua table as null or an object.
    if value is None or value == {}:
        return []
    require(isinstance(value, list) and len(value) <= limit)
    return value


def validate(report):
    require(isinstance(report, dict) and report.get("schema") == "slf.hq_archive/1" and report.get("available") is True)
    hq = report.get("headquarters")
    require(machine(hq))
    counts = {k: report.get(k) for k in ("retained", "complete", "failed", "cancelled", "evicted_worldwide")}
    require(all(integer(v, 64 if k != "evicted_worldwide" else 10**9) for k, v in counts.items()))
    counts = {k: int(v) for k, v in counts.items()}
    require(sum(counts[k] for k in ("complete", "failed", "cancelled")) == counts["retained"])
    rows = array(report.get("reports"), 8)
    require(len(rows) == min(counts["retained"], 8))
    clean, seen = [], set()
    for r in rows:
        require(isinstance(r, dict) and r.get("hq") == hq and machine(r.get("body")))
        require(name(r.get("id"), 128) and r["id"] not in seen and name(r.get("offer"), 40) and name(r.get("reason"), 240))
        seen.add(r["id"])
        status = r.get("status")
        require(isinstance(status, str) and status in ("complete", "failed", "cancelled"))
        require(integer(r.get("steps"), 24) and integer(r.get("bid"), 24) and integer(r.get("revision"), 10**9) and number(r.get("yaw"), math.pi))
        p, g = vec(r.get("position")), vec(r.get("goal"))
        samples = array(r.get("samples"), 5)
        if status == "complete":
            require(p["y"] == g["y"] and math.hypot(p["x"]-g["x"], p["z"]-g["z"]) <= 0.4)
        else:
            require(not samples)
        out = []
        for sample in samples:
            require(isinstance(sample, dict) and name(sample.get("node"), 128))
            out.append({"position": vec(sample.get("position")), "node": sample["node"]})
        clean.append({**{k: r[k] for k in ("id", "hq", "body", "offer", "status", "reason", "yaw")},
                      **{k: int(r[k]) for k in ("steps", "revision", "bid")}, "position": p, "goal": g, "samples": out})
    for status in ("complete", "failed", "cancelled"):
        require(sum(r["status"] == status for r in clean) <= counts[status])
    return {"schema": "slf.hq_archive/1", "available": True, "headquarters": hq, **counts, "reports": clean}


class ReportMirror:
    """One latest snapshot, lost on host restart; no control capabilities."""
    def __init__(self):
        self.snapshot = None
        self.sequence = 0

    def publish(self, args):
        report = validate(args.get("report"))
        raw = json.dumps(report, sort_keys=True, separators=(",", ":"), allow_nan=False).encode()
        require(len(raw) <= 16384)
        digest = hashlib.sha256(raw).hexdigest()
        if self.snapshot is None or self.snapshot["sha256"] != digest:
            self.sequence += 1
            self.snapshot = {"schema": "slf.hq_mirror/1", "available": True, "sequence": self.sequence, "received_unix_s": int(time.time()), "sha256": digest, "report": report}
        return {"sequence": self.sequence, "sha256": digest}

    def latest(self, args):
        require(args == {})
        if self.snapshot is None:
            return {"schema": "slf.hq_mirror/1", "available": False}
        return json.loads(json.dumps(self.snapshot))

    def register(self, registry):
        registry.register("fleet.report_publish", "Publish an inert HQ evidence snapshot", {"report": {}}, self.publish, mode="effect")
        registry.register("fleet.report_latest", "Read the latest explicitly published HQ snapshot", {}, self.latest, mode="read")
