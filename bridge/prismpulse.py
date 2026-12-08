"""Optional, bounded PrismPulse protocol-1 adapter; no Prism imports."""
import json
import math
import re
import socket
import time

CHANNEL = re.compile(r"[A-Za-z0-9_-]{1,48}\Z")


class PrismPulse:
    def __init__(self, port, token, channels=(), timeout=1.0):
        if type(port) is not int or not 1 <= port <= 65535:
            raise ValueError("invalid PrismPulse port")
        if not isinstance(token, str) or not 16 <= len(token) <= 256 or not token.isascii() or not token.isprintable():
            raise ValueError("invalid PrismPulse session token")
        if not 0 < timeout <= 2:
            raise ValueError("invalid timeout")
        self.channels = frozenset(channels)
        if len(self.channels) > 256 or any(not isinstance(c, str) or not CHANNEL.fullmatch(c) for c in self.channels):
            raise ValueError("invalid channel allowlist")
        self.port, self.token, self.timeout = port, token, timeout

    def _call(self, op, **fields):
        packet = json.dumps(dict(op=op, token=self.token, **fields), allow_nan=False, separators=(",", ":")).encode() + b"\n"
        if len(packet) > 16384:
            raise ValueError("request too large")
        deadline = time.monotonic() + self.timeout
        def remaining():
            left = deadline - time.monotonic()
            if left <= 0:
                raise TimeoutError("deadline expired")
            return left
        try:
            with socket.create_connection(("127.0.0.1", self.port), remaining()) as sock:
                sock.settimeout(remaining())
                sock.sendall(packet)
                buf = bytearray()
                while b"\n" not in buf:
                    sock.settimeout(remaining())
                    chunk = sock.recv(4096)
                    if not chunk or len(buf) + len(chunk) > 65536:
                        raise ConnectionError("invalid response framing")
                    buf.extend(chunk)
            line, _, tail = buf.partition(b"\n")
            if tail:
                raise ValueError("unexpected response data")
            def reject(value):
                raise ValueError("invalid JSON constant")
            reply = json.loads(line, parse_constant=reject)
            if not isinstance(reply, dict) or type(reply.get("ok")) is not bool:
                raise ValueError("invalid response")
            # Prevent non-finite numeric overflow in otherwise legal JSON.
            json.dumps(reply, allow_nan=False)
        except (OSError, ValueError, RecursionError, UnicodeError):
            return {"status": "uncertain" if op == "publish" else "unavailable", "reason": "connection_or_protocol_failure"}
        if not reply["ok"]:
            return {"status": "rejected", "reason": "provider_rejected"}
        return {"status": "ok", "reply": reply}

    def hello(self, args):
        if args:
            raise ValueError("hello takes no arguments")
        result = self._call("hello")
        if result["status"] == "ok":
            r = result["reply"]
            if r.get("protocol") != 1 or not isinstance(r.get("ops"), list):
                return {"status": "unavailable", "reason": "incompatible_protocol"}
        return result

    def telemetry(self, args):
        if args:
            raise ValueError("telemetry takes no arguments")
        return self._call("telemetry")

    def publish(self, args):
        values = args.get("values")
        if set(args) != {"values"} or not isinstance(values, dict) or not values or len(values) > 256:
            raise ValueError("expected named channel values")
        for name, value in values.items():
            if name not in self.channels or type(value) not in (int, float) or not 0 <= value <= 1:
                raise ValueError("ungranted channel or invalid value")
        return self._call("publish", values=values)

    def register(self, registry):
        registry.register("prism.hello", "Discover PrismPulse protocol and connection status", {}, self.hello, mode="read", panel={"version": 1, "title": "PrismPulse status", "fields": [], "field_count": 0})
        registry.register("prism.telemetry", "Read rendered-output telemetry and sample age", {}, self.telemetry, mode="read", panel={"version": 1, "title": "PrismPulse telemetry", "fields": [], "field_count": 0})
        if self.channels:
            registry.register("prism.publish", "Send normalized values to explicitly granted PrismPulse channels", {"values": {sorted(self.channels)[0]: 0.5}}, self.publish)
