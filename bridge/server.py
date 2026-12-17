"""Loopback-only M0 bridge. Run: python -m bridge.server"""
import argparse
import hmac
import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer

from .capabilities import make_registry

MAX_BODY = 65536


def make_server(token, registry, port=8765, *, hq_reader_token=None):
    if not isinstance(token, str) or len(token) < 16 or not token.isascii() or not token.isalnum():
        raise ValueError("token must contain at least 16 ASCII letters/digits")

    if hq_reader_token is not None and (not isinstance(hq_reader_token, str) or len(hq_reader_token) < 16 or not hq_reader_token.isascii() or not hq_reader_token.isalnum() or hmac.compare_digest(token, hq_reader_token)):
        raise ValueError("HQ reader token must be distinct and contain at least 16 ASCII letters/digits")

    class Handler(BaseHTTPRequestHandler):
        def setup(self):
            super().setup()
            self.connection.settimeout(5)

        def reply(self, status, payload):
            data = json.dumps(payload, allow_nan=False).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(data)

        def fail(self, status, message):
            self.reply(status, {"ok": False, "error": message})

        def do_POST(self):
            auth = self.headers.get("Authorization", "").encode("utf-8")
            owner = hmac.compare_digest(auth, ("Bearer " + token).encode("ascii"))
            reader = hq_reader_token is not None and hmac.compare_digest(auth, ("Bearer " + hq_reader_token).encode("ascii"))
            if not owner and not reader:
                return self.fail(401, "unauthorized")
            if reader and self.path != "/v1/read":
                return self.fail(403, "HQ reader is read-only")
            if self.path not in ("/v1/capabilities", "/v1/invoke", "/v1/read"):
                return self.fail(404, "unknown endpoint")
            try:
                n = int(self.headers.get("Content-Length", "0"))
                if not 0 < n <= MAX_BODY:
                    return self.fail(413, "invalid body length")
                raw = self.rfile.read(n)
                if len(raw) != n:
                    return self.fail(400, "incomplete request")
                def reject_constant(value):
                    raise ValueError("non-finite JSON constant")
                body = json.loads(raw, parse_constant=reject_constant)
                if not isinstance(body, dict):
                    raise ValueError("expected JSON object")
                if reader and body.get("capability") != "fleet.report_latest":
                    return self.fail(403, "HQ reader scope exceeded")
                if self.path == "/v1/capabilities":
                    result = registry.catalog()
                else:
                    if self.path == "/v1/read" and not any(e["name"] == body.get("capability") and e.get("mode") == "read" for e in registry.catalog()):
                        return self.fail(403, "capability is not declared read-only")
                    result = registry.invoke(body.get("capability"), body.get("args", {}))
                # Validate serializability before sending headers.
                json.dumps(result, allow_nan=False)
            except (ValueError, TypeError, RecursionError):
                return self.fail(400, "invalid input or capability request")
            except (OSError, RuntimeError):
                return self.fail(400, "workspace or host operation failed")
            self.reply(200, {"ok": True, "result": result})

    return HTTPServer(("127.0.0.1", port), Handler)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--workspace", help="optional directory exposed read-only")
    parser.add_argument("--prism-port", type=int, help="opt-in PrismPulse IPC port (distinct from HTTP port)")
    parser.add_argument("--prism-channel", action="append", default=[], help="explicit writable channel; repeat for more")
    parser.add_argument("--mailbox", help="optional SQLite object mailbox path")
    parser.add_argument("--destination", action="append", default=[], help="granted object destination; repeat")
    parser.add_argument("--hq-reports", action="store_true", help="opt-in latest HQ snapshot mirror")
    parser.add_argument("--nsr", action="store_true", help="enable trusted local NSR circuit proposals")
    args = parser.parse_args()
    token = os.environ.get("LUANTI_IDE_TOKEN", "")
    registry = make_registry(args.workspace)
    if args.nsr:
        from .nsr import NSR
        try:
            NSR().register(registry)
        except ImportError:
            parser.error("--nsr requires a compatible trusted NSR checkout on PYTHONPATH")
    if args.prism_port is not None:
        from .prismpulse import PrismPulse
        if args.prism_port == args.port:
            parser.error("PrismPulse and HTTP bridge must use different ports")
        PrismPulse(args.prism_port, os.environ.get("PRISMPULSE_TOKEN", ""), args.prism_channel).register(registry)
    elif args.prism_channel:
        parser.error("--prism-channel requires --prism-port")
    if args.mailbox:
        from .mailbox import Mailbox
        Mailbox(args.mailbox, args.destination).register(registry)
    elif args.destination:
        parser.error("--destination requires --mailbox")
    reader_token = os.environ.get("LUANTI_HQ_READER_TOKEN")
    if args.hq_reports:
        from .hq_reports import ReportMirror
        ReportMirror().register(registry)
    elif reader_token is not None:
        parser.error("LUANTI_HQ_READER_TOKEN requires --hq-reports")
    with make_server(token, registry, args.port, hq_reader_token=reader_token) as server:
        print("Luanti IDE bridge: http://127.0.0.1:%s" % server.server_port, flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
