"""Run with python -m tools.verify_inhabitation NEW_DIRECTORY under Xvfb on Linux."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import tempfile
import threading

from bridge.capabilities import make_registry
from bridge.hq_reports import ReportMirror
from bridge.nsr import NSR
from bridge.server import make_server

ROOT = Path(__file__).resolve().parents[1]


def check(ok, reason):
    if not ok:
        raise RuntimeError(reason)


def run(args, folder, server, token, mirror):
    home = folder / "home"
    home.mkdir()
    env = dict(os.environ, HOME=str(home), MINETEST_GAME_PATH=str(ROOT / "games"))
    font = subprocess.check_output(["fc-match", "-f", "%{file}", "sans"], text=True)
    config = folder / "test.conf"
    summaries = {}
    initial = {}

    def session(case, mode="nsr", mapping="reversed"):
        label = mode + "-" + mapping if case == "trial" else case
        world = folder / ("handover" if case == "restore" else label)
        if case == "seed":
            fixture = world / "worldmods" / "labtest"
            fixture.mkdir(parents=True)
            (fixture / "mod.conf").write_text("name = labtest\ndepends = lab_world, lab_machines\n")
            shutil.copyfile(ROOT / "tests/engine/init.lua", fixture / "init.lua")
            (world / "world.mt").write_text("gameid = luanti_ide_lab\nbackend = sqlite3\n"
                                            "player_backend = sqlite3\nauth_backend = sqlite3\n"
                                            "mod_storage_backend = sqlite3\n")
        elif case != "restore":
            shutil.copytree(folder / "seed", world)
        config.write_text(f"""enable_sound = false
fps_max = 20
screen_w = 960
screen_h = 640
font_path = {font}
mono_font_path = {font}
fallback_font_path = {font}
secure.http_mods = luanti_ide
luanti_ide.port = {server.server_port}
luanti_ide.token = {token}
labtest.disposable = yes
labtest.case = {case}
labtest.mode = {mode}
labtest.mapping = {mapping}
""")
        if case == "native":
            config.write_text("\n".join(line for line in config.read_text().splitlines()
                                        if not line.startswith(("luanti_ide.", "secure.http_mods"))) + "\n")
        logfile = args.out / (label + ".log")
        with logfile.open("xb") as log:
            subprocess.run([args.luanti, "--go", "--world", str(world), "--config", str(config),
                            "--gameid", "luanti_ide_lab", "--logfile", ""], cwd=folder,
                           env=env, stdout=log, stderr=subprocess.STDOUT, timeout=50, check=True)
        text = logfile.read_text(errors="replace")
        check("LABTEST finished" in text and "ERROR[" not in text, logfile)
        rows = [json.loads(line.split("[IDE-LAB] ", 1)[1]) for line in text.splitlines()
                if "[IDE-LAB] " in line]
        check(not any(r.get("status") == "FAIL" for r in rows), logfile)

        def events(key):
            return [r for r in rows if r.get("event") == key]

        check(any(r.get("stage") == "INHABIT" and r["status"] == "PASS"
                  for r in events("auto_summary")), "missing diagnostics")
        if case == "seed":
            receipt, = events("report_publish")
            check(receipt["status"] == "confirmed" and receipt["sha256"] == mirror.snapshot["sha256"]
                  and mirror.snapshot["report"]["complete"] == 2, "publication")
            summaries[label] = receipt
        else:
            check(any(r["stage"] == "MACHINES" and r["status"] == "PASS"
                      for r in events("restart_digest")), "restart digest")
            terminal, = events("terminal")
            summaries[label] = terminal
            if case == "native":
                check(terminal["reason"] == "bridge_unavailable" and terminal["steps"] == 0
                      and events("assembly")[0]["metrics"]["moving_tool"]
                      and any(e["reason"] == "operator" for e in events("released")), label)
            elif case == "blocked":
                check(terminal["reason"] == "blocked_or_unloaded_space" and terminal["steps"] == 0, label)
            else:
                bound = events("bound")[-1]["binding"]
                motions = [r for r in events("motion") if r["binding"] == bound["id"]]
                start = motions[0]["before"] if motions else None
                if case == "trial":
                    check(len(events("calibrated")) == 1 and len(motions) >= 2, "missing probes")
                    start = motions[1]["after"]
                    check(initial.setdefault("pose", start) == start and
                          initial.setdefault("goal", bound["goal"]) == bound["goal"], "unmatched start")
                    motions = motions[2:]
                else:
                    check(events("bound")[-1]["memory"]["source"] != bound["body"], "transfer")
                    if case == "handover":
                        check(events("discarded") and events("assembly")[0]["metrics"] ==
                              {"parts": 8, "moving_tool": True}, "assembly or fencing")
                    elif case == "restore":
                        check(not events("calibrated"), "unexpected retraining")
                    elif case == "reprobe":
                        check(len(events("calibrated")) == 2, "missing target calibration")
                        motions = motions[2:]
                check(terminal["controller"] == mode and terminal["reverse"] == (mapping == "reversed")
                      and len(motions) == terminal["steps"] <= 12, "action accounting")
                p = motions[-1]["after"]["position"] if motions else start["position"]
                g = bound["goal"]
                distance = math.hypot(p["x"] - g["x"], p["z"] - g["z"])
                check(abs(distance - terminal["distance"]) < 1e-6, "distance")
                expected = case != "mismatch" and mode != "idle" and (mapping == "normal" or mode != "fixed")
                check((distance <= .4) == expected and terminal["reason"] ==
                      ("Reached" if expected else "Stopped short" if mode == "idle" else "Budget exhausted"),
                      "unexpected outcome, inspect " + label)
        print(label, summaries[label].get("reason", "confirmed"), flush=True)

    session("seed")
    session("handover")
    session("restore")
    session("native")
    session("blocked")
    session("mismatch", mapping="normal")
    session("reprobe", mapping="normal")
    for mapping in ("normal", "reversed"):
        for mode in ("fixed", "adaptive", "idle", "nsr"):
            session("trial", mode, mapping)
    evidence = {"sessions": summaries, "matched_start": initial,
                "sha256": {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
                           for p in sorted(args.out.glob("*.log"))}}
    (args.out / "summary.json").write_text(json.dumps(evidence, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("--luanti", default="luanti")
    args = parser.parse_args()
    args.out = args.out.resolve()
    args.out.mkdir(mode=0o700, parents=True)
    token = secrets.token_hex(24)
    registry = make_registry()
    mirror = ReportMirror()
    mirror.register(registry)
    NSR().register(registry)
    with make_server(token, registry, 0) as server, tempfile.TemporaryDirectory(dir=args.out) as tmp:
        worker = threading.Thread(target=server.serve_forever)
        worker.start()
        try:
            run(args, Path(tmp), server, token, mirror)
        finally:
            server.shutdown()
            worker.join()


if __name__ == "__main__":
    main()
