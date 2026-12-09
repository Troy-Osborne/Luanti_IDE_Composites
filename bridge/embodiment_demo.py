"""Run a small feedback controller or send a LIF program to a Luanti body."""

import argparse
import os
import time

from .embodiment_client import ClientError, EmbodimentClient


def signals(frame):
    sensors = frame["observation"]["sensors"]
    actuators = frame["actuators"]
    result = {}
    if "drive.x" in actuators:
        # Move east until blocked, then retreat west where there is room.
        result["drive.x"] = 0.5 if sensors["probe.east"] else -0.5 * sensors["probe.west"]
    for port in actuators:
        if port.startswith("joint."):
            result[port] = 0.25 if frame["tick"] % 4 < 2 else -0.25
    return result


def oscillator(frame):
    actuators = sorted(frame["actuators"])
    port = next((key for key in actuators if key.startswith("joint.")), None)
    if port is None and not actuators:
        raise ValueError("this body has no actuator for the example controller")
    return {
        "program": {
            "version": 1, "kind": "lif",
            "neurons": [{"id": "clock", "bias": 0.55, "leak": 1, "threshold": 1}],
            "outputs": {port or actuators[0]: {"neuron": "clock", "on": 0.45, "off": -0.2}},
        },
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--channel", default="nsr")
    parser.add_argument("--session", help="optional Luanti session ID")
    parser.add_argument("--body", help="optional deployed body ID")
    parser.add_argument("--propose-lif", action="store_true", help="submit one controller for in-game review")
    args = parser.parse_args()
    try:
        client = EmbodimentClient(os.environ.get("LUANTI_EMBODIMENT_TOKEN", ""), args.port)
        print(f"Waiting for running bodies on {args.channel}. Press Ctrl+C to stop.", flush=True)
        while True:
            for frame in client.observe(args.channel, session=args.session):
                if args.body is not None and frame["id"] != args.body:
                    continue
                try:
                    if args.propose_lif:
                        client.propose(frame, oscillator(frame))
                        print(f"Proposal queued for {frame['id']}. Open its Review tab in Luanti.", flush=True)
                        return
                    client.act(frame, signals(frame))
                except ClientError as error:
                    if error.status != 409:
                        raise
            time.sleep(0.15)
    except KeyboardInterrupt:
        return
    except (ValueError, OSError, ClientError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
