"""Local broker client and explicit one-result webhook relay. Standard library only."""
import argparse
import json
import os
import sys
import time
import uuid
from urllib import request, parse


class NoRedirect(request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def call(op, args, port=8765):
    token = os.environ["LUANTI_IDE_TOKEN"]
    mode = "read" if op in ("pull", "receive", "status") else "invoke"
    req = request.Request(
        f"http://127.0.0.1:{port}/v1/{mode}",
        data=json.dumps({"capability": "mailbox." + op, "args": args}, allow_nan=False).encode(),
        headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"},
    )
    with request.build_opener(NoRedirect()).open(req, timeout=5) as resp:
        data = resp.read(65537)
    if len(data) > 65536:
        raise ValueError("oversized broker response")
    result = json.loads(data)
    if not result.get("ok"):
        raise ValueError("broker rejected request")
    return result["result"]


def receive(destination, port, wait):
    deadline = time.monotonic() + wait
    while True:
        packet = call("receive", {"destination": destination}, port)
        if packet["available"] or time.monotonic() >= deadline:
            return packet
        time.sleep(min(1, max(0, deadline - time.monotonic())))


def forward(destination, url, port=8765):
    # URL supplied by the trusted relay operator, NEVER by a packet.
    target = parse.urlsplit(url)
    if target.username or target.password or not target.hostname or target.fragment:
        raise ValueError("invalid webhook URL")
    if target.scheme != "https" and not (target.scheme == "http" and target.hostname in ("127.0.0.1", "::1", "localhost")):
        raise ValueError("webhook requires HTTPS, or HTTP on loopback")
    packet = receive(destination, port, 0)
    if not packet["available"]:
        return packet
    event = {k: packet[k] for k in ("id", "route", "destination", "outcome", "trace")}
    event["input"] = json.loads(packet["payload"])
    event["result"] = json.loads(packet["result"])
    req = request.Request(url, data=json.dumps(event, allow_nan=False).encode(),
                          headers={"Content-Type": "application/json", "Idempotency-Key": packet["id"]})
    # No redirect, automatic retry, or broker credential forwarding.
    with request.build_opener(NoRedirect()).open(req, timeout=5) as resp:
        if not 200 <= resp.status < 300:
            raise RuntimeError("webhook failed")
    return call("ack", {"id": packet["id"], "destination": destination}, port)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--port", type=int, default=8765)
    sub = p.add_subparsers(dest="op", required=True)
    a = sub.add_parser("submit")
    a.add_argument("route")
    a.add_argument("destination")
    a.add_argument("payload", help="JSON text")
    a.add_argument("--id", default=None)
    a = sub.add_parser("receive")
    a.add_argument("destination")
    a.add_argument("--wait", type=int, default=0, choices=range(61), metavar="0..60")
    a = sub.add_parser("ack")
    a.add_argument("destination")
    a.add_argument("id")
    a = sub.add_parser("status")
    a.add_argument("id")
    a = sub.add_parser("forward")
    a.add_argument("destination")
    a.add_argument("url")
    args = p.parse_args()
    if args.op == "submit":
        id = args.id or uuid.uuid4().hex
        print("Packet ID: " + id, file=sys.stderr, flush=True)
        result = call("submit", {"id":id,"route":args.route,"destination":args.destination,"payload":args.payload}, args.port)
    elif args.op == "receive":
        result = receive(args.destination, args.port, args.wait)
    elif args.op == "forward":
        result = forward(args.destination, args.url, args.port)
    elif args.op == "ack":
        result = call("ack", {"id":args.id,"destination":args.destination}, args.port)
    else:
        result = call("status", {"id":args.id}, args.port)
    print(json.dumps(result, indent=2, ensure_ascii=True))


if __name__ == "__main__":
    main()
