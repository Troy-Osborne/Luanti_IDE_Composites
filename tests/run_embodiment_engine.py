"""Exercise the real Luanti engine, loopback bridge and world restart in a disposable world."""

import argparse
from functools import partial
import json
import os
from pathlib import Path
import secrets
import shutil
import socket
import subprocess
import sys
from tempfile import TemporaryDirectory
from threading import Thread
import time

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from bridge.capabilities import make_registry
from bridge.embodiment_client import ClientError, EmbodimentClient
from bridge.server import make_server


def available_port():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def wait_for_frame(client, process, tick):
    deadline = time.monotonic() + 15
    while process.poll() is None and time.monotonic() < deadline:
        for observed in client.observe("fixture"):
            if observed["tick"] == tick:
                return observed
        time.sleep(0.08)
    raise RuntimeError(f"engine did not publish observation at tick {tick}")


def external_flow(client, process):
    frame = wait_for_frame(client, process, 0)
    assert frame["name"] == "Fixture rover" and frame["project"] == "p1" and frame["source"] == "s1"
    assert frame["observation"]["sensors"]["probe.east"] == 1
    assert frame["observation"]["parts"]["core"] == {"x": 0, "y": 5, "z": 0, "yaw": 0}
    try:
        client.act(frame, {"unknown": 1})
    except ClientError as error:
        assert error.status == 400 and error.code == "invalid_actuator_signal"
    else:
        raise AssertionError("undeclared actuator was accepted")
    assert client.act(frame, {"drive.x": -1, "joint.motor": 0.75})["queued"]
    observed = wait_for_frame(client, process, 1)
    assert observed["observation"]["position"]["x"] == -0.5
    assert observed["observation"]["sensors"]["joint.motor"] == 0.75
    try:
        client.act(frame, {})
    except ClientError as error:
        assert error.status == 409
    else:
        raise AssertionError("old frame accepted")
    def part(x):
        return {
            "position": {"x": x, "y": 0, "z": 0},
            "anchors": {"left": {"x": -0.5, "y": 0, "z": 0}, "right": {"x": 0.5, "y": 0, "z": 0}},
        }

    blueprint = {
        "version": 1, "core": "core",
        "parts": {"core": part(0), "arm": part(1), "pod": part(-1)},
        "joints": [
            {"id": "motor", "kind": "hinge", "a": "core", "anchor_a": "right", "b": "arm", "anchor_b": "left"},
            {"id": "bolt", "kind": "fixed", "a": "core", "anchor_a": "left", "b": "pod", "anchor_b": "right"},
        ],
    }
    program = {
        "kind": "lif", "version": 1,
        "neurons": [{"id": "clock", "bias": 0.55, "leak": 1, "threshold": 1}],
        "outputs": {"joint.motor": {"neuron": "clock", "on": 0.7, "off": -0.2}},
    }
    assert client.propose(observed, {"blueprint": blueprint, "program": program})["queued"]


def run_session(command, env, path, marker, interact=None):
    try:
        with path.open("w", encoding="utf-8") as stream:
            process = subprocess.Popen(command, env=env, stdout=stream, stderr=subprocess.STDOUT)
            try:
                if interact:
                    interact(process)
                if process.wait(timeout=28) != 0:
                    raise RuntimeError("Luanti exited with an error")
            finally:
                if process.poll() is None:
                    process.terminate()
                    try:
                        process.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait(timeout=5)
        log = path.read_text(encoding="utf-8", errors="replace")
        assert f"[embodiment fixture] {marker}" in log
        events = [json.loads(line.split("[IDE-LAB] ", 1)[1]) for line in log.splitlines() if "[IDE-LAB] " in line]
        summaries = [event for event in events
                     if event.get("stage") == "EMBODIMENT" and event.get("event") == "auto_summary"]
        assert len(summaries) == 1 and summaries[0]["status"] == "PASS"
        assert ': ERROR[' not in log
        return summaries[0]["session"], int(summaries[0]["passed"])
    except Exception:
        print(path.read_text(encoding="utf-8", errors="replace"), file=sys.stderr)
        raise


def run(engine, path):
    user = path / "user"
    game = user / "games" / "luanti_ide_lab"
    shutil.copytree(ROOT / "games" / "luanti_ide_lab", game)
    shutil.copytree(ROOT / "tests" / "fixtures" / "embodiment_fixture", game / "mods" / "embodiment_fixture")
    token, application_token = secrets.token_hex(16), secrets.token_hex(16)
    with make_server(token, make_registry(), 0, embodiment_channels={"fixture": application_token}) as bridge:
        worker = Thread(target=bridge.serve_forever, daemon=True)
        worker.start()
        try:
            config = path / "test.conf"
            config.write_text(
                "bind_address = 127.0.0.1\nsecure.enable_security = true\nsecure.http_mods = lab_embodiment\n"
                f"lab_embodiment.external = true\nluanti_ide.port = {bridge.server_port}\nluanti_ide.token = {token}\n",
                encoding="ascii",
            )
            env = {**os.environ, "MINETEST_USER_PATH": str(user), "XDG_CACHE_HOME": str(path / "cache")}
            command = [engine, "--config", str(config), "--world", str(path / "world"),
                       "--logfile", "", "--gameid", "luanti_ide_lab", "--port", str(available_port())]
            client = EmbodimentClient(application_token, port=bridge.server_port)
            first, checks = run_session(command, env, path / "first.log", "SESSION_ONE_PASS",
                                        partial(external_flow, client))
            second, repeated = run_session(command, env, path / "second.log", "SESSION_TWO_PASS")
            assert first != second and checks == repeated
            print(f"Luanti passed {checks} boot checks in each of two sessions.")
            print("Engine verified collisions, loopback action, proposal review, local LIF execution and restart.")
        finally:
            bridge.shutdown()
            worker.join(timeout=5)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", default="luantiserver")
    parser.add_argument("--run-dir", type=Path, help="create this directory and retain the disposable logs/world")
    args = parser.parse_args()
    engine = shutil.which(args.engine)
    if not engine:
        parser.error("Luanti server executable not found")
    if args.run_dir:
        path = args.run_dir.resolve()
        path.mkdir(parents=True, exist_ok=False)
        run(engine, path)
    else:
        with TemporaryDirectory(prefix="luanti-embodiment-") as temporary:
            run(engine, Path(temporary))


if __name__ == "__main__":
    main()
