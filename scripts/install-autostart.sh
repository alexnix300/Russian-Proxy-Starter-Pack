#!/bin/bash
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
TARGET_API_HOST="${TARGET_API_HOST:-api.anthropic.com}"
SSH_KEY="${SSH_KEY_PATH_MAC:-$HOME/.ssh/id_ed25519}"
VPN_LOG_DIR="$HOME/VPN"

echo "=== Installing auto-start for proxy tunnels ==="
echo ""

# 1. SOCKS5 tunnel (user-level, already exists)
SOCKS_PLIST="$HOME/Library/LaunchAgents/com.proxy.socks-tunnel.plist"
if [ -f "$SOCKS_PLIST" ]; then
  launchctl unload "$SOCKS_PLIST" 2>/dev/null || true
  launchctl load "$SOCKS_PLIST"
  echo "1. SOCKS5 tunnel: LaunchAgent loaded"
else
  echo "1. SOCKS5 tunnel: MISSING — run setup-proxy.sh first"
fi

# 2. Anthropic direct tunnel (system-level, needs root)
ANTH_PLIST="/Library/LaunchDaemons/com.proxy.anthropic-tunnel.plist"

sudo tee "$ANTH_PLIST" >/dev/null << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.proxy.anthropic-tunnel</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/ssh</string>
        <string>-L</string>
        <string>__API_FORWARD__</string>
        <string>-N</string>
        <string>-o</string>
        <string>ServerAliveInterval=15</string>
        <string>-o</string>
        <string>ServerAliveCountMax=3</string>
        <string>-o</string>
        <string>ExitOnForwardFailure=yes</string>
        <string>-o</string>
        <string>StrictHostKeyChecking=no</string>
        <string>-o</string>
        <string>ConnectTimeout=10</string>
        <string>-i</string>
        <string>__SSH_KEY__</string>
        <string>__SSH_REMOTE__</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardErrorPath</key>
    <string>__VPN_LOG_DIR__/anthropic-tunnel.log</string>
    <key>StandardOutPath</key>
    <string>__VPN_LOG_DIR__/anthropic-tunnel.log</string>
</dict>
</plist>
EOF

sudo sed -i '' \
  -e "s|__API_FORWARD__|443:${TARGET_API_HOST}:443|g" \
  -e "s|__SSH_KEY__|${SSH_KEY}|g" \
  -e "s|__SSH_REMOTE__|${SSH_USER}@${PROXY_HOST}|g" \
  -e "s|__VPN_LOG_DIR__|${VPN_LOG_DIR}|g" \
  "$ANTH_PLIST"

sudo launchctl unload "$ANTH_PLIST" 2>/dev/null || true
sudo launchctl load "$ANTH_PLIST"
echo "2. Anthropic tunnel: LaunchDaemon loaded"

echo ""
echo "=== Done ==="
echo "Both tunnels will auto-start on reboot."
echo "No need to run setup-proxy.sh after reboot anymore."
