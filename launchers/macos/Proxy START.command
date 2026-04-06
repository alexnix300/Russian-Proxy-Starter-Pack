#!/bin/bash
# ============================================================
#  PROXY START — Double-click to start all proxy tunnels
#  Requires sudo (for port 443 tunnel)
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
SSH_USER="${SSH_USER:-root}"
SQUID_PORT="${SQUID_PORT:-3128}"
SOCKS_PORT="${SOCKS_PORT:-1080}"
SSH_KEY="${SSH_KEY_PATH_MAC:-$HOME/.ssh/id_ed25519}"
TARGET_API_HOST="${TARGET_API_HOST:-api.anthropic.com}"
IFS=',' read -r -a INTERFACES <<< "${MAC_INTERFACES:-Ethernet,Wi-Fi}"
IFS=',' read -r -a BYPASS <<< "${BYPASS_LIST:-localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12}"

cd "$SCRIPT_DIR"
clear

echo "======================================"
echo "  PROXY START — $(date '+%H:%M:%S')"
echo "======================================"
echo ""

# --- 1. SOCKS5 tunnel (browsers) ---
echo "=== 1. SOCKS5 tunnel (browsers) ==="
pkill -f "ssh -D $SOCKS_PORT.*$PROXY_HOST" 2>/dev/null && sleep 1 || true
ssh -D $SOCKS_PORT -N -f \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -o StrictHostKeyChecking=no \
  -o ConnectTimeout=10 \
  -i "$SSH_KEY" \
  ${SSH_USER}@${PROXY_HOST}
if pgrep -f "ssh -D $SOCKS_PORT.*$PROXY_HOST" >/dev/null 2>&1; then
  echo "  [OK] RUNNING on localhost:$SOCKS_PORT"
else
  echo "  [FAIL] Could not start SOCKS5 tunnel"
fi
echo ""

# --- 2. Direct tunnel for API ---
echo "=== 2. Direct tunnel for $TARGET_API_HOST ==="
sudo pkill -f "ssh -L 443:${TARGET_API_HOST}" 2>/dev/null && sleep 1 || true
sudo ssh -L 443:${TARGET_API_HOST}:443 -N -f \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -o StrictHostKeyChecking=no \
  -o ConnectTimeout=10 \
  -i "$SSH_KEY" \
  ${SSH_USER}@${PROXY_HOST}
if pgrep -f "ssh -L 443:${TARGET_API_HOST}" >/dev/null 2>&1; then
  echo "  [OK] localhost:443 -> ${TARGET_API_HOST}:443"
else
  echo "  [FAIL] Could not start API tunnel"
fi

# /etc/hosts entry
if ! grep -q "$TARGET_API_HOST" /etc/hosts; then
  echo "127.0.0.1 $TARGET_API_HOST" | sudo tee -a /etc/hosts >/dev/null
  echo "  [OK] Added /etc/hosts entry"
fi
echo ""

# --- 3. System proxy ---
echo "=== 3. Browser proxy (SOCKS5) ==="
for iface in "${INTERFACES[@]}"; do
  networksetup -setwebproxystate "$iface" off 2>/dev/null
  networksetup -setsecurewebproxystate "$iface" off 2>/dev/null
  networksetup -setautoproxystate "$iface" off 2>/dev/null
  networksetup -setsocksfirewallproxy "$iface" 127.0.0.1 $SOCKS_PORT 2>/dev/null
  networksetup -setsocksfirewallproxystate "$iface" on 2>/dev/null
  networksetup -setproxybypassdomains "$iface" "${BYPASS[@]}" 2>/dev/null
  echo "  [OK] $iface: SOCKS enabled"
done
echo ""

# --- 4. Verify ---
echo "=== 4. Quick verify ==="
echo -n "  SOCKS5:  "
curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"
echo ""
echo -n "  Squid:   "
curl -x http://${PROXY_HOST}:${SQUID_PORT} -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"
echo ""
echo -n "  API:     "
curl --noproxy '*' -s --max-time 5 -o /dev/null -w "HTTP %{http_code}\n" \
  https://${TARGET_API_HOST}/v1/messages \
  -H "x-api-key: test" -H "anthropic-version: 2023-06-01" 2>&1 || echo "FAILED"
echo ""

echo "======================================"
echo "  ALL DONE. Restart your browser."
echo "======================================"
echo ""
read -p "Press Enter to close..."
