#!/bin/sh
set -eu
[ "$(id -u)" = 0 ] || { echo "Run with sudo or as root." >&2; exit 1; }
exec python3 - <<'PY'
import json
from urllib.request import Request, urlopen
from urllib.error import HTTPError, URLError
from pathlib import Path
values = dict(line.split("=", 1) for line in Path("/etc/luanti-evidence.env").read_text().splitlines() if "=" in line)
req = Request("http://127.0.0.1:18765/v1/read",
              data=b'{"capability":"fleet.report_latest","args":{}}',
              headers={"Authorization": "Bearer " + values["LUANTI_HQ_READER_TOKEN"], "Content-Type": "application/json"})
try:
    with urlopen(req, timeout=5) as response:
        result = json.load(response)
except (HTTPError, URLError, TimeoutError) as exc:
    raise SystemExit("Receiver unavailable or rejected: " + str(exc))
print(json.dumps(result, indent=2))
if not result.get("ok"):
    raise SystemExit(1)
PY
