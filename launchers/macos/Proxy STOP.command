#!/bin/bash
# ============================================================
#  PROXY STOP — Double-click to stop all proxy tunnels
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
TARGET_API_HOST="${TARGET_API_HOST:-api.anthropic.com}"
IFS=',' read -r -a INTERFACES <<< "${MAC_INTERFACES:-Ethernet,Wi-Fi}"

cd "$SCRIPT_DIR"
clear

echo "======================================"
echo "  PROXY STOP — $(date '+%H:%M:%S')"
echo "======================================"
echo ""

# --- 1. Kill SOCKS5 tunnel ---
echo -n "  SOCKS5 tunnel: "
if pkill -f "ssh -D 1080.*$PROXY_HOST" 2>/dev/null; then
  echo "STOPPED"
else
  echo "was not running"
fi

# --- 2. Kill API tunnel ---
echo -n "  API tunnel:    "
if sudo pkill -f "ssh -L 443:${TARGET_API_HOST}" 2>/dev/null; then
  echo "STOPPED"
else
  echo "was not running"
fi

# --- 3. Disable system proxy ---
echo -n "  System proxy:  "
for iface in "${INTERFACES[@]}"; do
  networksetup -setsocksfirewallproxystate "$iface" off 2>/dev/null
  networksetup -setwebproxystate "$iface" off 2>/dev/null
  networksetup -setsecurewebproxystate "$iface" off 2>/dev/null
  networksetup -setautoproxystate "$iface" off 2>/dev/null
done
echo "DISABLED"

echo ""
echo "======================================"
echo "  PROXY OFF. Restart your browser."
echo "======================================"
echo ""
read -p "Press Enter to close..."
