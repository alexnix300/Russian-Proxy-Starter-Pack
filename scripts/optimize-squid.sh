#!/bin/bash
# Run this ON the proxy server (ssh root@<PROXY_SERVER_IP>)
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

echo "=== Optimizing Squid on proxy server ==="

# Backup current config
cp /etc/squid/squid.conf /etc/squid/squid.conf.backup.$(date +%Y%m%d%H%M%S)
echo "Backed up current config."

cat > /etc/squid/squid.conf << 'EOF'
# --- Port ---
http_port ${SQUID_PORT}

# --- Access control ---
acl allowed_clients src ${SQUID_ALLOWED_CLIENTS}
http_access allow allowed_clients
http_access deny all

# --- DNS optimization ---
dns_nameservers 1.1.1.1 8.8.8.8 9.9.9.9
dns_timeout 5 seconds
positive_dns_ttl 6 hours
negative_dns_ttl 30 seconds

# --- Connection tuning ---
connect_timeout 15 seconds
read_timeout 5 minutes
client_lifetime 6 hours
pconn_timeout 120 seconds
persistent_connection_after_error on
detect_broken_pconn on

# --- Caching (speeds up repeated requests) ---
cache_mem 256 MB
maximum_object_size_in_memory 4 MB
maximum_object_size 128 MB
cache_dir ufs /var/spool/squid 2048 16 256
cache_replacement_policy heap LFUDA
memory_replacement_policy heap GDSF

# --- Cache tuning ---
refresh_pattern -i \.(gif|png|jpg|jpeg|ico|webp|svg)$ 43200 90% 86400
refresh_pattern -i \.(css|js|woff|woff2|ttf|eot)$ 43200 90% 86400
refresh_pattern -i \.(deb|rpm|tar|gz|tgz|bz2|zip)$ 43200 90% 86400
refresh_pattern ^ftp: 10080 90% 43200
refresh_pattern . 0 20% 4320

# --- Large response support (fixes npm registry etc.) ---
reply_body_max_size 0
request_body_max_size 0
read_ahead_gap 256 KB
client_request_buffer_max_size 512 KB

# --- Performance ---
pipeline_prefetch on
half_closed_clients off
via off
forwarded_for delete
reply_header_max_size 64 KB
request_header_max_size 64 KB

# --- Logging (minimal for speed) ---
access_log daemon:/var/log/squid/access.log squid
cache_log /var/log/squid/cache.log
strip_query_terms on
buffered_logs on
EOF

echo "Config written."

# Ensure cache directory exists
mkdir -p /var/spool/squid
squid -z 2>/dev/null || true
echo "Cache directory initialized."

# Apply
squid -k parse 2>&1 && echo "Config syntax OK." || { echo "Config ERROR — rolling back"; cp /etc/squid/squid.conf.backup.* /etc/squid/squid.conf; exit 1; }

systemctl restart squid
echo "Squid restarted."

systemctl status squid --no-pager | head -10
echo ""
echo "=== Optimization complete ==="
echo ""
echo "Changes applied:"
echo "  - Fast DNS resolvers (Cloudflare 1.1.1.1 + Google 8.8.8.8 + Quad9)"
echo "  - DNS caching (6h positive, 30s negative)"
echo "  - 256MB memory cache + 2GB disk cache"
echo "  - Persistent connections (120s keepalive)"
echo "  - Pipeline prefetch enabled"
echo "  - Buffered logging (less I/O)"
echo "  - Privacy headers stripped (via, forwarded-for)"
echo "  - Aggressive cache refresh patterns for static assets"
