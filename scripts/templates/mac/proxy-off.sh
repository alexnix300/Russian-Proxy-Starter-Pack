#!/usr/bin/env bash
set -euo pipefail

ENV_FILE="$HOME/.proxy-env"
mapfile -t SERVICES < <(networksetup -listallnetworkservices | sed '1d' | sed '/^\*/d')

for service in "${SERVICES[@]}"; do
  networksetup -setwebproxystate "$service" off 2>/dev/null || true
  networksetup -setsecurewebproxystate "$service" off 2>/dev/null || true
  networksetup -setsocksfirewallproxystate "$service" off 2>/dev/null || true
  networksetup -setautoproxystate "$service" off 2>/dev/null || true
  echo "Disabled proxies on: $service"
done

rm -f "$ENV_FILE"
unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy NO_PROXY no_proxy || true

echo ""
echo "Proxy disabled for macOS system services."
echo "Terminal env vars cleared for this shell session."
