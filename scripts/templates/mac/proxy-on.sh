#!/usr/bin/env bash
set -euo pipefail

if [ "${1:-}" = "" ] || [ "${2:-}" = "" ]; then
  echo "Usage: bash proxy-on.sh <PROXY_HOST> <PROXY_PORT>"
  exit 1
fi

PROXY_HOST="$1"
PROXY_PORT="$2"
NO_PROXY_VALUE="localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12"
ENV_FILE="$HOME/.proxy-env"

mapfile -t SERVICES < <(networksetup -listallnetworkservices | sed '1d' | sed '/^\*/d')

if [ "${#SERVICES[@]}" -eq 0 ]; then
  echo "No active network services found."
  exit 1
fi

for service in "${SERVICES[@]}"; do
  networksetup -setwebproxy "$service" "$PROXY_HOST" "$PROXY_PORT"
  networksetup -setsecurewebproxy "$service" "$PROXY_HOST" "$PROXY_PORT"
  networksetup -setwebproxystate "$service" on
  networksetup -setsecurewebproxystate "$service" on
  networksetup -setproxybypassdomains "$service" localhost 127.0.0.1 "*.local"
  echo "Enabled HTTP/HTTPS proxy on: $service"
done

cat > "$ENV_FILE" <<EOF
export HTTP_PROXY="http://${PROXY_HOST}:${PROXY_PORT}"
export HTTPS_PROXY="http://${PROXY_HOST}:${PROXY_PORT}"
export http_proxy="http://${PROXY_HOST}:${PROXY_PORT}"
export https_proxy="http://${PROXY_HOST}:${PROXY_PORT}"
export NO_PROXY="${NO_PROXY_VALUE}"
export no_proxy="${NO_PROXY_VALUE}"
EOF

echo ""
echo "Proxy enabled for macOS system services."
echo "To enable proxy in current terminal session, run:"
echo "  source \"$ENV_FILE\""
