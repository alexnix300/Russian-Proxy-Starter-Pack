#!/usr/bin/env bash
set -euo pipefail

# -----------------------------
# Edit these placeholders first
# -----------------------------
SQUID_PORT="3128"
ALLOWED_CLIENTS="203.0.113.10 198.51.100.0/24"

echo "Installing Squid..."
sudo apt-get update -y
sudo apt-get install -y squid

echo "Backing up current config..."
if [ -f /etc/squid/squid.conf ]; then
  sudo cp /etc/squid/squid.conf "/etc/squid/squid.conf.backup.$(date +%Y%m%d%H%M%S)"
fi

echo "Writing new Squid config..."
sudo tee /etc/squid/squid.conf >/dev/null <<EOF
http_port ${SQUID_PORT}

acl allowed_clients src ${ALLOWED_CLIENTS}
http_access allow allowed_clients
http_access deny all

access_log /var/log/squid/access.log
cache_log /var/log/squid/cache.log
EOF

echo "Validating Squid config..."
sudo squid -k parse

echo "Restarting service..."
sudo systemctl restart squid
sudo systemctl enable squid

echo "Opening firewall port if UFW is enabled..."
if command -v ufw >/dev/null 2>&1; then
  sudo ufw allow "${SQUID_PORT}/tcp" || true
fi

echo "Done."
echo "Service status:"
sudo systemctl --no-pager --full status squid | sed -n '1,12p'
