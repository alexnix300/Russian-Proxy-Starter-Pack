#!/bin/bash
set -e

INTERFACES=("Ethernet" "Wi-Fi")
BYPASS=("localhost" "127.0.0.1" "*.local" "192.168.0.0/16" "10.0.0.0/8" "172.16.0.0/12")

echo "=== Step 1: Start SOCKS5 tunnel ==="
bash ~/VPN/socks-tunnel.sh
echo ""

echo "=== Step 2: Disable old HTTP proxy, enable SOCKS ==="
for iface in "${INTERFACES[@]}"; do
  echo "--- $iface ---"
  networksetup -setwebproxystate "$iface" off
  networksetup -setsecurewebproxystate "$iface" off
  networksetup -setautoproxystate "$iface" off 2>/dev/null
  networksetup -setsocksfirewallproxy "$iface" 127.0.0.1 1080
  networksetup -setsocksfirewallproxystate "$iface" on
  networksetup -setproxybypassdomains "$iface" "${BYPASS[@]}"
  echo "  SOCKS proxy enabled."
done
echo ""

echo "=== Verify ==="
for iface in "${INTERFACES[@]}"; do
  echo "--- $iface ---"
  networksetup -getsocksfirewallproxy "$iface"
  echo ""
done

echo -n "Proxy IP: "
curl --socks5-hostname 127.0.0.1:1080 -s https://ifconfig.me 2>/dev/null || echo "FAILED"
echo ""
echo ""
echo "=== Done. Restart browser. ==="
