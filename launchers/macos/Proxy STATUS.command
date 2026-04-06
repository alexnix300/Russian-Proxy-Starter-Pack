#!/bin/bash
# ============================================================
#  PROXY STATUS — Double-click to check proxy health
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
ENV_FILE="$ROOT_DIR/.env.local"

if [ ! -f "$ENV_FILE" ]; then
  echo "Missing $ENV_FILE. Copy .env.example to .env.local and fill values."
  read -p "Press Enter to close..."
  exit 1
fi

set -a
source "$ENV_FILE"
set +a

PROXY_HOST="${PROXY_HOST:?Missing PROXY_HOST in .env.local}"
SOCKS_PORT="${SOCKS_PORT:-1080}"
SQUID_PORT="${SQUID_PORT:-3128}"
TARGET_API_HOST="${TARGET_API_HOST:-api.anthropic.com}"
IFS=',' read -r -a INTERFACES <<< "${MAC_INTERFACES:-Ethernet,Wi-Fi}"

cd "$SCRIPT_DIR"
clear

echo "============================================"
echo "  PROXY STATUS — $(date '+%H:%M:%S')"
echo "============================================"
echo ""

# --- Tunnels ---
echo "=== TUNNELS ==="
if pgrep -f "ssh -D $SOCKS_PORT.*$PROXY_HOST" >/dev/null 2>&1; then
  echo "  SOCKS5 tunnel:  [RUNNING]  (PID $(pgrep -f "ssh -D $SOCKS_PORT.*$PROXY_HOST"))"
else
  echo "  SOCKS5 tunnel:  [STOPPED]"
fi

if pgrep -f "ssh -L 443:$TARGET_API_HOST" >/dev/null 2>&1; then
  echo "  API tunnel:     [RUNNING]  (PID $(pgrep -f "ssh -L 443:$TARGET_API_HOST"))"
else
  echo "  API tunnel:     [STOPPED]"
fi
echo ""

# --- Environment ---
echo "=== TERMINAL PROXY ==="
if [ -n "$HTTP_PROXY" ]; then
  echo "  Squid:  ON  ($HTTP_PROXY)"
else
  echo "  Squid:  OFF"
fi
echo ""

# --- System proxy ---
echo "=== SYSTEM PROXY ==="
for iface in "${INTERFACES[@]}"; do
  enabled=$(networksetup -getsocksfirewallproxy "$iface" 2>/dev/null | grep "^Enabled" | awk '{print $2}')
  echo "  $iface SOCKS: $enabled"
done
echo ""

# --- Hosts file ---
echo "=== /etc/hosts ==="
entry=$(grep "$TARGET_API_HOST" /etc/hosts 2>/dev/null)
if [ -n "$entry" ]; then
  echo "  $entry"
else
  echo "  NO ENTRY for $TARGET_API_HOST"
fi
echo ""

# --- Connectivity ---
echo "=== CONNECTIVITY ==="
echo -n "  Direct IP:   "
curl --noproxy '*' -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"
echo ""
echo -n "  SOCKS5 IP:   "
curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"
echo ""
echo -n "  Squid IP:    "
curl -x http://$PROXY_HOST:$SQUID_PORT -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"
echo ""
echo -n "  API tunnel:  "
curl --noproxy '*' -s --max-time 5 -o /dev/null -w "HTTP %{http_code}\n" \
  https://$TARGET_API_HOST/v1/messages \
  -H "x-api-key: test" -H "anthropic-version: 2023-06-01" 2>&1 || echo "FAILED"
echo ""

echo "============================================"
echo ""
read -p "Press Enter to close..."
