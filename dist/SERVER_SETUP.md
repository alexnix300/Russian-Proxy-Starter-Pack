# Proxy Server Setup (Linux)

Run all commands on the proxy server (Ubuntu/Debian).

## 1. Install Squid

```bash
apt update && apt install -y squid
```

## 2. Configure Squid

Replace `<CLIENT_IP>` with the public IP of each client machine.

```bash
cp /etc/squid/squid.conf /etc/squid/squid.conf.original

cat > /etc/squid/squid.conf << 'EOF'
# --- Port ---
http_port 3128

# --- Access control ---
# Add one line per client IP
acl allowed_clients src <CLIENT_IP>
# acl allowed_clients src <ANOTHER_CLIENT_IP>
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

# --- Caching ---
cache_mem 256 MB
maximum_object_size_in_memory 4 MB
maximum_object_size 128 MB
cache_dir ufs /var/spool/squid 2048 16 256
cache_replacement_policy heap LFUDA
memory_replacement_policy heap GDSF

# --- Cache refresh patterns ---
refresh_pattern -i \.(gif|png|jpg|jpeg|ico|webp|svg)$ 43200 90% 86400
refresh_pattern -i \.(css|js|woff|woff2|ttf|eot)$ 43200 90% 86400
refresh_pattern -i \.(deb|rpm|tar|gz|tgz|bz2|zip)$ 43200 90% 86400
refresh_pattern ^ftp: 10080 90% 43200
refresh_pattern . 0 20% 4320

# --- Large response support ---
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

# --- Logging ---
access_log daemon:/var/log/squid/access.log squid
cache_log /var/log/squid/cache.log
strip_query_terms on
buffered_logs on
EOF
```

## 3. Initialize and Start

```bash
mkdir -p /var/spool/squid
squid -z                     # Initialize cache
squid -k parse               # Validate config
systemctl enable squid
systemctl restart squid
systemctl status squid
```

## 4. Configure SSH for Tunneling

Edit `/etc/ssh/sshd_config`:

```
AllowTcpForwarding yes
GatewayPorts no
PermitTunnel yes
```

```bash
systemctl restart sshd
```

## 5. Firewall

```bash
ufw allow 22/tcp                            # SSH
ufw allow from <CLIENT_IP> to any port 3128 # Squid (per client)
ufw enable
```

## 6. Adding New Clients

```bash
# 1. Add their IP to /etc/squid/squid.conf:
#    acl allowed_clients src <NEW_IP>
# 2. Reload:
squid -k reconfigure

# 3. On the client, run install.sh (macOS) or install.bat (Windows)
```

## 7. Maintenance

```bash
# Check Squid status
systemctl status squid

# Restart Squid
systemctl restart squid

# View access log
tail -f /var/log/squid/access.log

# Check port
ss -tlnp | grep 3128
```
