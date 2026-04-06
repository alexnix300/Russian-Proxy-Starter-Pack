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
SOCKS_PORT="${SOCKS_PORT:-1080}"
SQUID_PORT="${SQUID_PORT:-3128}"
TARGET_API_HOST="${TARGET_API_HOST:-api.anthropic.com}"

echo "============================================"
echo " Proxy Diagnostic — $(date)"
echo "============================================"
echo ""

echo "=== 1. SYSTEM PROXY SETTINGS ==="
for iface in "Ethernet" "Wi-Fi"; do
  echo ""
  echo "--- $iface ---"
  echo "HTTP proxy:"
  networksetup -getwebproxy "$iface" 2>/dev/null
  echo "HTTPS proxy:"
  networksetup -getsecurewebproxy "$iface" 2>/dev/null
  echo "SOCKS proxy:"
  networksetup -getsocksfirewallproxy "$iface" 2>/dev/null
  echo "PAC:"
  networksetup -getautoproxyurl "$iface" 2>/dev/null
  echo "Bypass domains:"
  networksetup -getproxybypassdomains "$iface" 2>/dev/null
done

echo ""
echo "=== 2. SSH SOCKS5 TUNNEL ==="
if pgrep -f "ssh -D $SOCKS_PORT" >/dev/null 2>&1; then
  echo "  STATUS: RUNNING (PID: $(pgrep -f "ssh -D $SOCKS_PORT"))"
else
  echo "  STATUS: NOT RUNNING"
fi

echo ""
echo "=== 3. ENVIRONMENT VARIABLES ==="
echo "  HTTP_PROXY=$HTTP_PROXY"
echo "  HTTPS_PROXY=$HTTPS_PROXY"
echo "  http_proxy=$http_proxy"
echo "  https_proxy=$https_proxy"
echo "  ALL_PROXY=$ALL_PROXY"
echo "  NO_PROXY=$NO_PROXY"

echo ""
echo "=== 4. CONNECTIVITY TESTS ==="

echo ""
echo "--- 4a. Direct (no proxy) ---"
echo -n "  ifconfig.me: "
DIRECT_IP=$(curl --noproxy '*' -s --max-time 5 https://ifconfig.me 2>&1)
echo "${DIRECT_IP:-FAILED}"

echo ""
echo "--- 4b. SOCKS5 tunnel (localhost:1080) ---"
echo -n "  ifconfig.me: "
SOCKS_IP=$(curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 https://ifconfig.me 2>&1)
echo "${SOCKS_IP:-FAILED}"
echo -n "  api.anthropic.com: "
curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 -o /dev/null -w "HTTP %{http_code} in %{time_total}s\n" https://$TARGET_API_HOST/v1/messages 2>&1 || echo "FAILED"
echo -n "  api.openai.com: "
curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 -o /dev/null -w "HTTP %{http_code} in %{time_total}s\n" https://api.openai.com/v1/models 2>&1 || echo "FAILED"
echo -n "  google.com: "
curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 -o /dev/null -w "HTTP %{http_code} in %{time_total}s\n" https://google.com 2>&1 || echo "FAILED"

echo ""
echo "--- 4c. Squid HTTP proxy ($PROXY_HOST:$SQUID_PORT) ---"
echo -n "  ifconfig.me: "
SQUID_IP=$(curl -x http://$PROXY_HOST:$SQUID_PORT -s --max-time 5 https://ifconfig.me 2>&1)
echo "${SQUID_IP:-FAILED}"
echo -n "  api.anthropic.com: "
curl -x http://$PROXY_HOST:$SQUID_PORT -s --max-time 5 -o /dev/null -w "HTTP %{http_code} in %{time_total}s\n" https://$TARGET_API_HOST/v1/messages 2>&1 || echo "FAILED"
echo -n "  api.openai.com: "
curl -x http://$PROXY_HOST:$SQUID_PORT -s --max-time 5 -o /dev/null -w "HTTP %{http_code} in %{time_total}s\n" https://api.openai.com/v1/models 2>&1 || echo "FAILED"
echo -n "  google.com: "
curl -x http://$PROXY_HOST:$SQUID_PORT -s --max-time 5 -o /dev/null -w "HTTP %{http_code} in %{time_total}s\n" https://google.com 2>&1 || echo "FAILED"

echo ""
echo "--- 4d. Via env vars (what terminal tools see) ---"
echo -n "  ifconfig.me: "
ENV_IP=$(curl -s --max-time 5 https://ifconfig.me 2>&1)
echo "${ENV_IP:-FAILED}"
echo -n "  api.anthropic.com: "
curl -s --max-time 5 -o /dev/null -w "HTTP %{http_code} in %{time_total}s\n" https://$TARGET_API_HOST/v1/messages 2>&1 || echo "FAILED"

echo ""
echo "=== 5. SPEED COMPARISON ==="
echo ""
echo -n "  Direct google.com:  "
curl --noproxy '*' -s --max-time 5 -o /dev/null -w "%{time_total}s\n" https://google.com 2>&1 || echo "FAILED"
echo -n "  SOCKS5 google.com:  "
curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 -o /dev/null -w "%{time_total}s\n" https://google.com 2>&1 || echo "FAILED"
echo -n "  Squid google.com:   "
curl -x http://$PROXY_HOST:$SQUID_PORT -s --max-time 5 -o /dev/null -w "%{time_total}s\n" https://google.com 2>&1 || echo "FAILED"

echo ""
echo -n "  Direct claude.ai:   "
curl --noproxy '*' -s --max-time 5 -o /dev/null -w "%{time_total}s (HTTP %{http_code})\n" https://claude.ai 2>&1 || echo "BLOCKED"
echo -n "  SOCKS5 claude.ai:   "
curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 -o /dev/null -w "%{time_total}s (HTTP %{http_code})\n" https://claude.ai 2>&1 || echo "FAILED"
echo -n "  Squid claude.ai:    "
curl -x http://$PROXY_HOST:$SQUID_PORT -s --max-time 5 -o /dev/null -w "%{time_total}s (HTTP %{http_code})\n" https://claude.ai 2>&1 || echo "FAILED"

echo ""
echo "=== 6. PORT LISTENING ==="
echo -n "  localhost:$SOCKS_PORT (SOCKS): "
nc -z 127.0.0.1 $SOCKS_PORT 2>/dev/null && echo "OPEN" || echo "CLOSED"

echo ""
echo "============================================"
echo " Diagnostic complete"
echo "============================================"
