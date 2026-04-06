#!/bin/bash
# Master proxy setup — run this to fix everything.
# Browsers: SOCKS5 tunnel (fast)
# Terminal: Squid HTTP proxy (general tools)
# Claude Code: Direct SSH tunnel to api.anthropic.com (bypasses Squid)
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="$ROOT_DIR/.env.local"

if [ ! -f "$ENV_FILE" ]; then
  echo "Missing $ENV_FILE. Copy .env.example to .env.local and fill values."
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

echo "======================================"
echo " Proxy Setup — $(date '+%H:%M:%S')"
echo "======================================"
echo ""

# --- Step 1: SSH SOCKS5 tunnel (browsers) ---
echo "=== 1. SOCKS5 tunnel (browsers) ==="
pkill -f "ssh -D $SOCKS_PORT.*$PROXY_HOST" 2>/dev/null && sleep 1
ssh -D $SOCKS_PORT -N -f \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -o StrictHostKeyChecking=no \
  -o ConnectTimeout=10 \
  -i "$SSH_KEY" \
  ${SSH_USER}@$PROXY_HOST
echo "  RUNNING on localhost:$SOCKS_PORT"
echo ""

# --- Step 2: Direct tunnel for api.anthropic.com (Claude Code) ---
echo "=== 2. Direct tunnel for $TARGET_API_HOST ==="
pkill -f "ssh -L 443:${TARGET_API_HOST}" 2>/dev/null && sleep 1

# Port 443 requires root
sudo ssh -L 443:${TARGET_API_HOST}:443 -N -f \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -o StrictHostKeyChecking=no \
  -o ConnectTimeout=10 \
  -i "$SSH_KEY" \
  ${SSH_USER}@$PROXY_HOST
echo "  RUNNING: localhost:443 → ${TARGET_API_HOST}:443"

# Add /etc/hosts entry if not already there
if ! grep -q "$TARGET_API_HOST" /etc/hosts; then
  echo "  Adding /etc/hosts entry..."
  echo "127.0.0.1 $TARGET_API_HOST" | sudo tee -a /etc/hosts >/dev/null
fi
echo "  /etc/hosts: $(grep "$TARGET_API_HOST" /etc/hosts)"
echo ""

# --- Step 3: System proxy for browsers ---
echo "=== 3. Browser proxy (SOCKS5 on both interfaces) ==="
for iface in "${INTERFACES[@]}"; do
  networksetup -setwebproxystate "$iface" off 2>/dev/null
  networksetup -setsecurewebproxystate "$iface" off 2>/dev/null
  networksetup -setautoproxystate "$iface" off 2>/dev/null
  networksetup -setsocksfirewallproxy "$iface" 127.0.0.1 $SOCKS_PORT
  networksetup -setsocksfirewallproxystate "$iface" on
  networksetup -setproxybypassdomains "$iface" "${BYPASS[@]}"
  echo "  $iface: SOCKS enabled"
done
echo ""

# --- Step 4: Verify ---
echo "=== 4. Verify ==="
echo -n "  SOCKS tunnel (browsers): "
curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"
echo ""

echo -n "  Anthropic tunnel (Claude Code): "
curl --noproxy '*' -s --max-time 5 -o /dev/null -w "HTTP %{http_code} in %{time_total}s\n" \
  https://${TARGET_API_HOST}/v1/messages \
  -H "x-api-key: test" -H "anthropic-version: 2023-06-01" 2>&1 || echo "FAILED"

echo -n "  Squid (other terminal tools): "
curl -x http://$PROXY_HOST:$SQUID_PORT -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"
echo ""
echo ""

echo "======================================"
echo " Done. RESTART YOUR BROWSER."
echo ""
echo " Browsers   → SOCKS5 tunnel"
echo " Claude Code → direct SSH tunnel"
echo " Other tools → Squid HTTP proxy"
echo "======================================"
