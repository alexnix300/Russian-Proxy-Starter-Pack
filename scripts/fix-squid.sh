#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="$ROOT_DIR/.env.local"

if [ -f "$ENV_FILE" ]; then
  set -a
  source "$ENV_FILE"
  set +a
fi

SQUID_PORT="${SQUID_PORT:-3128}"
SQUID_ALLOWED_CLIENTS="${SQUID_ALLOWED_CLIENTS:-127.0.0.1}"
PROXY_HOST="${PROXY_HOST:-127.0.0.1}"

echo "=== Step 1: Rollback to working config ==="
BACKUP=$(ls -t /etc/squid/squid.conf.backup.* 2>/dev/null | head -1)
if [ -z "$BACKUP" ]; then
  echo "No backup found! Writing minimal working config..."
  cat > /etc/squid/squid.conf << 'EOF'
http_port __SQUID_PORT__
acl allowed_clients src __SQUID_ALLOWED_CLIENTS__
http_access allow allowed_clients
http_access deny all
access_log /var/log/squid/access.log
EOF
  sed -i "s|__SQUID_PORT__|$SQUID_PORT|g; s|__SQUID_ALLOWED_CLIENTS__|$SQUID_ALLOWED_CLIENTS|g" /etc/squid/squid.conf
else
  echo "Restoring: $BACKUP"
  cp "$BACKUP" /etc/squid/squid.conf
fi

echo "Restarting Squid..."
systemctl restart squid
echo "Waiting 8 seconds for full startup..."
sleep 8

echo ""
echo "--- Squid status ---"
systemctl status squid --no-pager | head -5
echo ""

echo "--- Port check ---"
ss -tlnp | grep "$SQUID_PORT" || echo "PORT $SQUID_PORT NOT LISTENING"
echo ""

echo "--- Test from server (via public IP) ---"
curl -x http://$PROXY_HOST:$SQUID_PORT -s -o /dev/null -w "httpbin: HTTP %{http_code}  Total: %{time_total}s\n" --max-time 10 https://httpbin.org/ip 2>&1 || echo "FAILED"
curl -x http://$PROXY_HOST:$SQUID_PORT -s -o /dev/null -w "google:  HTTP %{http_code}  Total: %{time_total}s\n" --max-time 10 https://google.com 2>&1 || echo "FAILED"
echo ""

echo "--- Current config ---"
cat /etc/squid/squid.conf
echo ""
echo "=== Rollback complete. Test from Mac now. ==="
