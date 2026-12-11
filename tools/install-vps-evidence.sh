#!/bin/sh
# Run as root from a reviewed checkout on Debian/systemd.
set -eu
umask 077
[ "$(id -u)" = 0 ] || { echo "Run with sudo or as root." >&2; exit 1; }
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
dest=/opt/luanti-evidence
env=/etc/luanti-evidence.env
unit=/etc/systemd/system/luanti-evidence.service
for p in "$dest" "$env" "$unit" /var/lib/luanti-evidence /var/lib/private/luanti-evidence; do
    if [ -e "$p" ] || [ -L "$p" ]; then
        echo "Existing $p; refusing overwrite. Inspect existing installation." >&2
        exit 1
    fi
done
command -v python3 >/dev/null
command -v systemctl >/dev/null
python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",18765)); s.close()'
cd "$root"
python3 -m unittest discover -s tests -p test_evidence_vps.py
install -d -m 0755 "$dest" "$dest/bridge"
for f in __init__.py capabilities.py hq_reports.py server.py evidence_vps.py; do
    install -m 0644 "$root/bridge/$f" "$dest/bridge/$f"
done
python3 -c 'import secrets; print("LUANTI_IDE_TOKEN="+secrets.token_hex(32)); print("LUANTI_HQ_READER_TOKEN="+secrets.token_hex(32))' > "$env"
chmod 0600 "$env"
install -m 0644 "$root/tools/luanti-evidence.service" "$unit"
systemctl daemon-reload
systemctl enable --now luanti-evidence.service
systemctl --no-pager status luanti-evidence.service
# A running process is not enough: require an authenticated read.
attempt=0
until sh "$root/tools/read-vps-evidence.sh"; do
    attempt=$((attempt + 1))
    if [ "$attempt" -ge 5 ]; then
        echo "Receiver readiness check failed. Inspect journalctl -u luanti-evidence; installed files preserved." >&2
        exit 1
    fi
    sleep 1
done
echo "Receiver installed on VPS 127.0.0.1:18765."
echo "Inspect credentials privately with: sudo cat /etc/luanti-evidence.env"
echo "No nginx, firewall, existing project or SSH configuration changed."
