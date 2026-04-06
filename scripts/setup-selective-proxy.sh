#!/bin/bash
set -e

PAC_PATH="$HOME/VPN/proxy.pac"
PAC_URL="file://$PAC_PATH"

echo "=== Setting up selective proxy ==="
echo ""

echo "Step 1: Disable old global proxy on Ethernet..."
networksetup -setwebproxystate "Ethernet" off
networksetup -setsecurewebproxystate "Ethernet" off
echo "  Global proxy disabled."
echo ""

echo "Step 2: Enable PAC (auto-config) proxy..."
networksetup -setautoproxyurl "Ethernet" "$PAC_URL"
networksetup -setautoproxystate "Ethernet" on
echo "  PAC URL set to: $PAC_URL"
echo ""

echo "Step 3: Verify..."
networksetup -getautoproxyurl "Ethernet"
echo ""

echo "=== Done ==="
echo ""
echo "Browsers will now:"
echo "  - Use proxy ONLY for blocked domains (claude.ai, openai.com, etc.)"
echo "  - Connect directly for everything else (google.com, yandex.ru, etc.)"
echo ""
echo "To edit which domains use proxy, edit: $PAC_PATH"
