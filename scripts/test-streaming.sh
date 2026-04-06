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
SOCKS_PORT="${SOCKS_PORT:-1080}"
TARGET_API_HOST="${TARGET_API_HOST:-api.anthropic.com}"

echo "=== Test 1: Squid — simple request ==="
echo -n "  $TARGET_API_HOST (GET): "
curl -x http://$PROXY_HOST:$SQUID_PORT -s --max-time 10 -o /dev/null -w "HTTP %{http_code} in %{time_total}s\n" \
  https://$TARGET_API_HOST/v1/messages \
  -H "x-api-key: test" \
  -H "anthropic-version: 2023-06-01" 2>&1 || echo "FAILED"

echo ""
echo "=== Test 2: Squid — streaming POST (what Claude Code does) ==="
echo "  Sending streaming request via Squid (5s timeout)..."
RESULT=$(curl -x http://$PROXY_HOST:$SQUID_PORT -s --max-time 5 -N \
  https://$TARGET_API_HOST/v1/messages \
  -H "content-type: application/json" \
  -H "x-api-key: test" \
  -H "anthropic-version: 2023-06-01" \
  -d '{"model":"claude-sonnet-4-20250514","max_tokens":10,"stream":true,"messages":[{"role":"user","content":"hi"}]}' 2>&1)
echo "  Response: $RESULT"

echo ""
echo "=== Test 3: SOCKS5 — streaming POST ==="
echo "  Sending streaming request via SOCKS5 tunnel (5s timeout)..."
RESULT2=$(curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 -N \
  https://$TARGET_API_HOST/v1/messages \
  -H "content-type: application/json" \
  -H "x-api-key: test" \
  -H "anthropic-version: 2023-06-01" \
  -d '{"model":"claude-sonnet-4-20250514","max_tokens":10,"stream":true,"messages":[{"role":"user","content":"hi"}]}' 2>&1)
echo "  Response: $RESULT2"

echo ""
echo "=== Test 4: Direct — streaming POST ==="
echo "  Sending streaming request directly (5s timeout)..."
RESULT3=$(curl --noproxy '*' -s --max-time 5 -N \
  https://$TARGET_API_HOST/v1/messages \
  -H "content-type: application/json" \
  -H "x-api-key: test" \
  -H "anthropic-version: 2023-06-01" \
  -d '{"model":"claude-sonnet-4-20250514","max_tokens":10,"stream":true,"messages":[{"role":"user","content":"hi"}]}' 2>&1)
echo "  Response: $RESULT3"

echo ""
echo "=== Done ==="
