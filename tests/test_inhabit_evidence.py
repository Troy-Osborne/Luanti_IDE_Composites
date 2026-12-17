"""Replay the retained LAB-021 kinematic observations without engine or peer."""
import hashlib
import json
import math
from pathlib import Path
import unittest


class Evidence(unittest.TestCase):
    def test_retained_trace(self):
        folder = Path(__file__).resolve().parents[1] / "docs/evidence"
        summary = json.loads((folder / "LAB-021-summary.json").read_text())
        raw = (folder / "LAB-021-traces.jsonl").read_bytes()
        self.assertEqual(hashlib.sha256(raw).hexdigest(), summary["trace_sha256"])
        live, poses, pending, decisions, completed = {}, {}, {}, {}, set()
        seen = set()
        for line in raw.splitlines():
            row = json.loads(line)
            event, case = row["event"], row["case"]
            if event == "bound":
                b = row["binding"]
                self.assertNotIn(case, live)
                live[case] = b
            elif event == "released":
                self.assertEqual(live.pop(case)["id"], row["binding"])
            elif event == "request":
                obs = row["observation"]
                key = case, obs["ticket"]
                self.assertNotIn(key, seen)
                seen.add(key)
                self.assertEqual(live[case]["id"], row["binding"])
                pending[key] = row["binding"], obs
            elif event in ("discarded", "reply"):
                binding, obs = pending.pop((case, row["ticket"]))
                if event == "discarded":
                    self.assertNotEqual(live.get(case, {}).get("id"), binding)
                else:
                    self.assertEqual(live[case]["id"], binding)
                    if obs["task"] == "seek" and row["accepted"] in ("left", "right", "forward"):
                        self.assertNotIn(case, decisions)
                        decisions[case] = row["accepted"], obs["revision"]
            elif event == "motion":
                b, before = live[case], row["before"]
                self.assertEqual(b["id"], row["binding"])
                self.assertEqual(b["body"], before["machine"])
                key = case, b["body"]
                if key in poses:
                    self.assertEqual(before, poses[key])
                if case in decisions:
                    self.assertEqual(decisions.pop(case), (row["proposed"], before["revision"]))
                action = row["proposed"]
                if b["reverse"]:
                    action = {"left": "right", "right": "left"}.get(action, action)
                self.assertEqual(action, row["applied"])
                if "error" in row:
                    self.assertEqual(case, "blocked")
                    self.assertNotIn("after", row)
                    continue
                after = poses[key] = row["after"]
                self.assertEqual(after["revision"], before["revision"] + 1)
                self.assertEqual(after["machine"], before["machine"])
                p, yaw = before["position"], before["yaw"]
                x, z = p["x"], p["z"]
                if action == "forward":
                    x -= .5 * math.sin(yaw)
                    z += .5 * math.cos(yaw)
                else:
                    yaw += {"left": -.15, "right": .15}[action]
                self.assertAlmostEqual(after["position"]["x"], x)
                self.assertAlmostEqual(after["position"]["z"], z)
                self.assertEqual(after["position"]["y"], p["y"])
                self.assertAlmostEqual(math.remainder(after["yaw"] - yaw, math.tau), 0)
            elif event in ("terminal", "report_publish"):
                self.assertEqual({k: v for k, v in row.items() if k != "case"}, summary["sessions"][case])
                self.assertNotIn(case, completed)
                completed.add(case)
        self.assertEqual(completed, set(summary["sessions"]))
        self.assertFalse(live or pending or decisions)
