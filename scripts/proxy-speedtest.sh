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
SQUID_PORT="${SQUID_PORT:-3128}"
TARGET_API_HOST="${TARGET_API_HOST:-api.anthropic.com}"
PROXY="http://${PROXY_HOST}:${SQUID_PORT}"
TARGETS=(
  "https://httpbin.org/ip"
  "https://google.com"
  "https://api.openai.com/v1/models"
  "https://${TARGET_API_HOST}/v1/messages"
  "https://registry.npmjs.org/react"
)

FMT="  DNS:%{time_namelookup}s  TCP:%{time_connect}s  TLS:%{time_appconnect}s  FirstByte:%{time_starttransfer}s  Total:%{time_total}s  Size:%{size_download}B\n"

echo "==========================================="
echo " Proxy Speed Test — $(date)"
echo "==========================================="
echo ""

# --- Base latency ---
echo "=== 1. Ping to proxy server ==="
ping -c 5 "$PROXY_HOST" 2>/dev/null | tail -1
echo ""

# --- Latency comparison ---
echo "=== 2. Latency comparison (direct vs proxy) ==="
echo ""

for url in "${TARGETS[@]}"; do
  domain=$(echo "$url" | awk -F/ '{print $3}')
  echo "--- $domain ---"

  echo -n "  DIRECT: "
  direct=$(curl --noproxy '*' -s -o /dev/null -w "$FMT" "$url" 2>&1)
  if [ $? -eq 0 ]; then echo "$direct"; else echo "  BLOCKED/FAILED"; fi

  echo -n "  PROXY:  "
  proxy=$(curl -x "$PROXY" -s -o /dev/null -w "$FMT" "$url" 2>&1)
  if [ $? -eq 0 ]; then echo "$proxy"; else echo "  FAILED"; fi

  echo ""
done

# --- Throughput test ---
echo "=== 3. Download speed (10MB test file) ==="
echo ""

echo -n "  DIRECT:  "
curl --noproxy '*' -s -o /dev/null -w "Total:%{time_total}s  Speed:%{speed_download}B/s  Size:%{size_download}B\n" \
  "https://speed.hetzner.de/10MB.bin" 2>&1 || echo "BLOCKED/FAILED"

echo -n "  PROXY:   "
curl -x "$PROXY" -s -o /dev/null -w "Total:%{time_total}s  Speed:%{speed_download}B/s  Size:%{size_download}B\n" \
  "https://speed.hetzner.de/10MB.bin" 2>&1 || echo "FAILED"

echo ""

# --- Multiple sequential requests (connection reuse test) ---
echo "=== 4. Sequential requests (5x httpbin, tests connection reuse) ==="
echo ""

echo "  DIRECT:"
for i in $(seq 1 5); do
  echo -n "    #$i "
  curl --noproxy '*' -s -o /dev/null -w "Total:%{time_total}s\n" https://httpbin.org/ip 2>&1 || echo "FAILED"
done
echo ""

echo "  PROXY:"
for i in $(seq 1 5); do
  echo -n "    #$i "
  curl -x "$PROXY" -s -o /dev/null -w "Total:%{time_total}s\n" https://httpbin.org/ip 2>&1 || echo "FAILED"
done
echo ""

# --- Current Squid config on server ---
echo "=== 5. Current external IPs ==="
echo -n "  Direct IP:  "
curl --noproxy '*' -s https://ifconfig.me 2>&1 || echo "BLOCKED"
echo ""
echo -n "  Proxy IP:   "
curl -x "$PROXY" -s https://ifconfig.me 2>&1 || echo "FAILED"
echo ""
echo ""

echo "=== Done ==="
echo "Copy-paste the output above and share it so we can analyze the bottlenecks."
