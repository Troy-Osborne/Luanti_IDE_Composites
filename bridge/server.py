"""Authenticated loopback bridge. Run: python -m bridge.server"""
import argparse
import hmac
import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer

from .capabilities import make_registry
from .embodiment import Mailbox, MailboxError, identifier

MAX_BODY = 65536
MAX_EXCHANGE_BODY = 262144
EXCHANGE = "/v1/embodiment/exchange"


def valid_token(token):
    return isinstance(token, str) and len(token) >= 16 and token.isascii() and token.isalnum()


def bearer(token):
    return ("Bearer " + token).encode("ascii")


def make_server(token, registry, port=8765, *, embodiment_token=None, embodiment_channels=None):
    if not valid_token(token):
        raise ValueError("token must contain at least 16 ASCII letters/digits")
    game_bearer = bearer(token)
    embodiment_routes, application_bearers = {}, {}
    channels = {} if embodiment_channels is None else embodiment_channels
    if not isinstance(channels, dict) or len(channels) > 16 or not all(identifier(ch, 40) for ch in channels):
        raise ValueError("provide up to 16 valid embodiment channels")
    credentials = list(channels.items())
    if embodiment_token is not None:
        credentials.append((None, embodiment_token))
    for channel, credential in credentials:
        if not valid_token(credential):
            raise ValueError("embodiment tokens must contain at least 16 ASCII letters/digits")
        header = bearer(credential)
        if header == game_bearer or header in application_bearers:
            raise ValueError("each embodiment token must be distinct from the game token and other application tokens")
        application_bearers[header] = channel
    if application_bearers:
        mailbox = Mailbox()
        embodiment_routes = {
            EXCHANGE: mailbox.exchange,
            "/v1/embodiment/observe": mailbox.observe,
            "/v1/embodiment/submit": mailbox.submit,
        }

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
            route = embodiment_routes.get(self.path)
            application_route = route is not None and self.path != EXCHANGE
            channel_scope = None
            if application_route:
                for header, channel in application_bearers.items():
                    if hmac.compare_digest(auth, header):
                        channel_scope = channel
                        break
                else:
                    return self.fail(401, "unauthorized")
            elif not hmac.compare_digest(auth, game_bearer):
                return self.fail(401, "unauthorized")
            if not route and self.path not in ("/v1/capabilities", "/v1/invoke", "/v1/read"):
                return self.fail(404, "unknown endpoint")
            try:
                n = int(self.headers.get("Content-Length", "0"))
                limit = MAX_EXCHANGE_BODY if self.path == EXCHANGE and route else MAX_BODY
                if not 0 < n <= limit:
                    return self.fail(413, "invalid body length")
                raw = self.rfile.read(n)
                if len(raw) != n:
                    return self.fail(400, "incomplete request")
                def reject_constant(value):
                    raise ValueError("non-finite JSON constant")
                body = json.loads(raw, parse_constant=reject_constant)
                if not isinstance(body, dict):
                    raise ValueError("expected JSON object")
                if application_route:
                    result = route(body, channel_scope=channel_scope)
                elif route:
                    result = route(body)
                elif self.path == "/v1/capabilities":
                    result = registry.catalog()
                else:
                    if self.path == "/v1/read" and not any(e["name"] == body.get("capability") and e.get("mode") == "read" for e in registry.catalog()):
                        return self.fail(403, "capability is not declared read-only")
                    result = registry.invoke(body.get("capability"), body.get("args", {}))
                # Validate serializability before sending headers.
                json.dumps(result, allow_nan=False)
            except MailboxError as error:
                return self.fail(error.status, str(error))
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
    parser.add_argument("--embodiment", action="store_true", help="enable the controller mailbox")
    parser.add_argument("--embodiment-channel", action="append", default=[], metavar="CHANNEL=ENV_VAR",
                        help="grant a token access to one channel; repeat for more")
    args = parser.parse_args()
    token = os.environ.get("LUANTI_IDE_TOKEN", "")
    registry = make_registry(args.workspace)
    if args.prism_port is not None:
        from .prismpulse import PrismPulse
        if args.prism_port == args.port:
            parser.error("PrismPulse and HTTP bridge must use different ports")
        PrismPulse(args.prism_port, os.environ.get("PRISMPULSE_TOKEN", ""), args.prism_channel).register(registry)
    elif args.prism_channel:
        parser.error("--prism-channel requires --prism-port")
    if not args.embodiment and args.embodiment_channel:
        parser.error("--embodiment-channel requires --embodiment")
    channels = {}
    for binding in args.embodiment_channel:
        channel, equals, variable = binding.partition("=")
        if not equals or not identifier(channel, 40) or channel in channels or not variable.isidentifier():
            parser.error("--embodiment-channel expects a unique CHANNEL=ENV_VAR binding")
        channels[channel] = os.environ.get(variable, "")
    embodiment_token = os.environ.get("LUANTI_EMBODIMENT_TOKEN") if args.embodiment else None
    if args.embodiment and embodiment_token is None and not channels:
        parser.error("--embodiment requires LUANTI_EMBODIMENT_TOKEN or at least one channel token")
    try:
        bridge = make_server(token, registry, args.port, embodiment_token=embodiment_token, embodiment_channels=channels)
    except ValueError as error:
        parser.error(str(error))
    with bridge as server:
        print("Luanti IDE bridge: http://127.0.0.1:%s" % server.server_port, flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
