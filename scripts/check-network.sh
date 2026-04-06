#!/bin/bash

echo "=== All network services ==="
networksetup -listallnetworkservices
echo ""

echo "=== Active network interfaces ==="
scutil --nwi
echo ""

echo "=== Default route ==="
route -n get default 2>/dev/null | head -10
echo ""

echo "=== Proxy settings per service ==="
for service in $(networksetup -listallnetworkservices | tail -n +2); do
  echo "--- $service ---"
  networksetup -getwebproxy "$service" 2>/dev/null
  echo ""
done
