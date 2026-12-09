"""Standard-library client for external applications that inhabit Luanti composites."""

import json
from urllib.error import HTTPError
from urllib.request import Request, urlopen


class ClientError(RuntimeError):
    def __init__(self, status, code):
        super().__init__(code)
        self.status = status
        self.code = code


class EmbodimentClient:
    def __init__(self, token, port=8765, timeout=3):
        if not isinstance(token, str) or len(token) < 16 or not token.isascii() or not token.isalnum():
            raise ValueError("provide the external embodiment token")
        if type(port) is not int or not 1 <= port <= 65535:
            raise ValueError("invalid bridge port")
        self._url = f"http://127.0.0.1:{port}/v1/embodiment/"
        self._token = token
        self._timeout = timeout

    def _post(self, endpoint, body):
        request = Request(self._url + endpoint, json.dumps(body, allow_nan=False).encode("utf-8"), {
            "Content-Type": "application/json", "Authorization": f"Bearer {self._token}",
        })
        try:
            response = urlopen(request, timeout=self._timeout)
        except HTTPError as error:
            with error:
                try:
                    code = json.load(error)["error"]
                except (ValueError, KeyError):
                    code = "bridge_request_failed"
            raise ClientError(error.code, code) from error
        with response:
            return json.load(response)["result"]

    def observe(self, channel, *, session=None):
        return self._post("observe", {"channel": channel, "session": session})["frames"]

    def _submit(self, frame, kind, value):
        body = {key: frame[key] for key in ("session", "id", "generation", "tick")}
        body.update(kind=kind, value=value)
        return self._post("submit", body)

    def act(self, frame, signals):
        return self._submit(frame, "actions", signals)

    def propose(self, frame, proposal):
        return self._submit(frame, "proposal", proposal)
