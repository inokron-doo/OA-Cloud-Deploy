#!/usr/bin/env bash
# Re-point the stack at this machine's current LAN IP after a network change.
#
# Only PUBLIC_HOST is IP-dependent (the backend uses it for the browser SSO
# redirect to the calendar and for password-reset links). The SPA uses relative
# paths and EXTRA_ALLOWED_HOSTS is "*", so nothing else needs touching.
#
# Usage:  ./set-host.sh            # auto-detect IP
#         ./set-host.sh 10.0.0.42  # set explicitly
set -euo pipefail
cd "$(dirname "$0")"

IP="${1:-$(ip route get 1.1.1.1 2>/dev/null | grep -oP 'src \K[0-9.]+' | head -1)}"
if [ -z "${IP:-}" ]; then
  echo "Could not auto-detect an IP. Pass one explicitly: ./set-host.sh <ip>" >&2
  exit 1
fi

if grep -q '^PUBLIC_HOST=' .env 2>/dev/null; then
  sed -i "s/^PUBLIC_HOST=.*/PUBLIC_HOST=${IP}/" .env
else
  printf '\nPUBLIC_HOST=%s\n' "$IP" >> .env
fi

echo "PUBLIC_HOST set to ${IP} — recreating backend so it picks up the new host..."
docker compose up -d backend
echo "Done. App: http://${IP}/   Calendar: http://${IP}:8002/"
