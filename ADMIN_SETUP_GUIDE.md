# Proxy Setup Guide — Admin Reference (macOS + Windows)

Universal setup guide for a 3-path SSH proxy system. No credentials or server-specific info included — fill in the placeholders marked with `<...>`.

> **Quick setup with installers:** See the `dist/` folder for self-contained interactive installers:
> - `dist/SERVER_SETUP.md` — server setup
> - `dist/macos/install.sh` — run on macOS, creates Desktop shortcuts (Start/Stop/Status)
> - `dist/windows/install.bat` — run on Windows as Admin, creates Desktop shortcuts (Start/Stop/Status)
>
> The installers ask for config interactively — no placeholder editing needed.

---

## Table of Contents

1. [Architecture Overview](#architecture-overview)
2. [Server Setup (Linux)](#server-setup-linux)
3. [Client Setup — macOS](#client-setup--macos)
4. [Client Setup — Windows](#client-setup--windows)
5. [Verification](#verification)
6. [Start / Stop / Status Commands](#start--stop--status-commands)
7. [Troubleshooting](#troubleshooting)

---

## Architecture Overview

```
Browsers    → SOCKS5 tunnel (localhost:1080)       ──SSH──→  Proxy Server  ──→  Internet
Claude Code → SSH port forward (localhost:443)      ──SSH──→  Proxy Server  ──→  api.anthropic.com
Terminal    → Squid HTTP proxy (<PROXY_HOST>:3128)  ─────────────────────────→  Internet
```

### Why three paths?

| Path | What it does | Limitation it solves |
|------|-------------|---------------------|
| SOCKS5 tunnel | Fast browser proxy via SSH | Node.js apps ignore SOCKS5 (`ALL_PROXY`) |
| Squid HTTP proxy | Works for all terminal/CLI tools | Breaks streaming APIs on second request (connection reuse bug) |
| Direct SSH tunnel | Forwards `api.anthropic.com` through SSH | Only handles one domain, but avoids Squid streaming bug |

### Port Map

| Component | Address | Protocol |
|-----------|---------|----------|
| SOCKS5 tunnel | `localhost:1080` | SOCKS5 over SSH |
| API tunnel | `localhost:443` | TCP port forward over SSH |
| Squid proxy | `<PROXY_HOST>:3128` | HTTP proxy |
| SSH | `<PROXY_HOST>:22` | SSH |

### Placeholders used in this document

| Placeholder | Description | Example |
|-------------|-------------|---------|
| `<PROXY_HOST>` | Proxy server public IP or hostname | `203.0.113.50` |
| `<SSH_USER>` | SSH username on the proxy server | `root` |
| `<SSH_KEY_PATH>` | Path to local SSH private key | `~/.ssh/id_ed25519` |
| `<CLIENT_IP>` | Public IP of the client machine | `198.51.100.10` |
| `<LOCAL_USER>` | Local OS username on the client machine | `admin` |
| `<TARGET_API_HOST>` | API hostname to tunnel directly | `api.anthropic.com` |
| `<BLOCKED_DOMAINS>` | Comma-separated list of domains that need proxying | `openai.com,claude.ai,discord.com` |

---

## Server Setup (Linux)

Run all commands on the proxy server (Ubuntu/Debian).

### 1. Install Squid

```bash
apt update && apt install -y squid
```

### 2. Configure Squid

```bash
cp /etc/squid/squid.conf /etc/squid/squid.conf.original
cat > /etc/squid/squid.conf << 'EOF'
# --- Port ---
http_port 3128

# --- Access control ---
# Add one IP per client machine. Add more lines as needed.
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

### 3. Initialize and start Squid

```bash
mkdir -p /var/spool/squid
squid -z                          # Initialize cache dirs
squid -k parse                    # Validate config syntax
systemctl enable squid
systemctl restart squid
systemctl status squid
```

### 4. Configure SSH server for tunneling

Edit `/etc/ssh/sshd_config` and ensure these settings:

```
AllowTcpForwarding yes
GatewayPorts no
PermitTunnel yes
```

Then restart SSH:

```bash
systemctl restart sshd
```

### 5. Firewall rules

```bash
ufw allow 22/tcp    # SSH
ufw allow 3128/tcp  # Squid (restrict to client IPs for security)
ufw enable
```

For tighter security, restrict Squid to known client IPs:

```bash
ufw allow from <CLIENT_IP> to any port 3128
```

### 6. Add a new client IP to Squid

When a new client machine needs access:

```bash
# Edit /etc/squid/squid.conf — add a new acl line:
#   acl allowed_clients src <NEW_CLIENT_IP>
# Then reload:
squid -k reconfigure
```

---

## Client Setup — macOS

### 1. Generate SSH key

```bash
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N ""
```

### 2. Copy key to server

```bash
ssh-copy-id -i ~/.ssh/id_ed25519 <SSH_USER>@<PROXY_HOST>
```

Verify passwordless login:

```bash
ssh -i ~/.ssh/id_ed25519 <SSH_USER>@<PROXY_HOST> echo "OK"
```

### 3. Create working directory

```bash
mkdir -p ~/VPN
```

### 4. Create master setup script — `~/VPN/setup-proxy.sh`

```bash
cat > ~/VPN/setup-proxy.sh << 'SCRIPT'
#!/bin/bash
set -e

# ============ CONFIGURATION — EDIT THESE ============
PROXY_HOST="<PROXY_HOST>"
SSH_USER="<SSH_USER>"
SQUID_PORT="3128"
SOCKS_PORT="1080"
SSH_KEY="$HOME/.ssh/id_ed25519"
TARGET_API_HOST="<TARGET_API_HOST>"
INTERFACES=("Ethernet" "Wi-Fi")
BYPASS=("localhost" "127.0.0.1" "*.local" "192.168.0.0/16" "10.0.0.0/8" "172.16.0.0/12")
# =====================================================

echo "======================================"
echo " Proxy Setup — $(date '+%H:%M:%S')"
echo "======================================"
echo ""

# --- Step 1: SOCKS5 tunnel (browsers) ---
echo "=== 1. SOCKS5 tunnel (browsers) ==="
pkill -f "ssh -D $SOCKS_PORT.*$PROXY_HOST" 2>/dev/null && sleep 1 || true
ssh -D $SOCKS_PORT -N -f \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -o StrictHostKeyChecking=no \
  -o ConnectTimeout=10 \
  -i "$SSH_KEY" \
  ${SSH_USER}@${PROXY_HOST}
echo "  RUNNING on localhost:$SOCKS_PORT"
echo ""

# --- Step 2: Direct tunnel for API (e.g. api.anthropic.com) ---
echo "=== 2. Direct tunnel for $TARGET_API_HOST ==="
sudo pkill -f "ssh -L 443:${TARGET_API_HOST}" 2>/dev/null && sleep 1 || true
sudo ssh -L 443:${TARGET_API_HOST}:443 -N -f \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -o StrictHostKeyChecking=no \
  -o ConnectTimeout=10 \
  -i "$SSH_KEY" \
  ${SSH_USER}@${PROXY_HOST}
echo "  RUNNING: localhost:443 → ${TARGET_API_HOST}:443"

# Add /etc/hosts entry if missing
if ! grep -q "$TARGET_API_HOST" /etc/hosts; then
  echo "  Adding /etc/hosts entry..."
  echo "127.0.0.1 $TARGET_API_HOST" | sudo tee -a /etc/hosts >/dev/null
fi
echo "  /etc/hosts: $(grep "$TARGET_API_HOST" /etc/hosts)"
echo ""

# --- Step 3: System proxy for browsers ---
echo "=== 3. Browser proxy (SOCKS5) ==="
for iface in "${INTERFACES[@]}"; do
  networksetup -setwebproxystate "$iface" off 2>/dev/null
  networksetup -setsecurewebproxystate "$iface" off 2>/dev/null
  networksetup -setautoproxystate "$iface" off 2>/dev/null
  networksetup -setsocksfirewallproxy "$iface" 127.0.0.1 $SOCKS_PORT
  networksetup -setsocksfirewallproxystate "$iface" on
  networksetup -setproxybypassdomains "$iface" "${BYPASS[@]}"
  echo "  $iface: SOCKS enabled"
done
echo ""

# --- Step 4: Verify ---
echo "=== 4. Verify ==="
echo -n "  SOCKS tunnel: "
curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"
echo ""
echo -n "  API tunnel: "
curl --noproxy '*' -s --max-time 5 -o /dev/null -w "HTTP %{http_code} in %{time_total}s\n" \
  https://${TARGET_API_HOST}/v1/messages \
  -H "x-api-key: test" -H "anthropic-version: 2023-06-01" 2>&1 || echo "FAILED"
echo -n "  Squid: "
curl -x http://${PROXY_HOST}:${SQUID_PORT} -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"
echo ""

echo "======================================"
echo " Done. RESTART YOUR BROWSER (Cmd+Q)."
echo "======================================"
SCRIPT
chmod +x ~/VPN/setup-proxy.sh
```

### 5. Create SOCKS tunnel script — `~/VPN/socks-tunnel.sh`

```bash
cat > ~/VPN/socks-tunnel.sh << 'SCRIPT'
#!/bin/bash

# ============ CONFIGURATION — EDIT THESE ============
PROXY_HOST="<PROXY_HOST>"
SSH_USER="<SSH_USER>"
SOCKS_PORT="1080"
SSH_KEY="$HOME/.ssh/id_ed25519"
# =====================================================

pkill -f "ssh -D $SOCKS_PORT.*$PROXY_HOST" 2>/dev/null
sleep 1

echo "Starting SOCKS5 tunnel..."
ssh -D $SOCKS_PORT -N -f \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -o StrictHostKeyChecking=no \
  -o ConnectTimeout=10 \
  -i "$SSH_KEY" \
  ${SSH_USER}@${PROXY_HOST}

pgrep -f "ssh -D $SOCKS_PORT.*$PROXY_HOST" >/dev/null 2>&1 \
  && echo "SOCKS5 running on localhost:$SOCKS_PORT" \
  || echo "FAILED"
SCRIPT
chmod +x ~/VPN/socks-tunnel.sh
```

### 6. Configure shell — append to `~/.zshrc`

```bash
cat >> ~/.zshrc << 'ZSHRC'

# === Proxy configuration ===
export HTTP_PROXY="http://<PROXY_HOST>:3128"
export HTTPS_PROXY="http://<PROXY_HOST>:3128"
export http_proxy="http://<PROXY_HOST>:3128"
export https_proxy="http://<PROXY_HOST>:3128"
export NO_PROXY="localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,<TARGET_API_HOST>"
export no_proxy="localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,<TARGET_API_HOST>"

tunnel-start() { bash ~/VPN/socks-tunnel.sh; }
tunnel-stop()  { pkill -f "ssh -D 1080.*<PROXY_HOST>" 2>/dev/null && echo "Tunnel stopped." || echo "No tunnel running."; }
proxy-off()    { unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy; echo "Proxy OFF"; }
proxy-on()     {
  export HTTP_PROXY="http://<PROXY_HOST>:3128"
  export HTTPS_PROXY="http://<PROXY_HOST>:3128"
  export http_proxy="http://<PROXY_HOST>:3128"
  export https_proxy="http://<PROXY_HOST>:3128"
  echo "Proxy ON"
}
proxy-status() {
  echo "=== Terminal (Squid) ==="
  [ -n "$HTTP_PROXY" ] && echo "  ON: $HTTP_PROXY" || echo "  OFF"
  echo ""
  echo "=== SOCKS5 tunnel (browsers) ==="
  pgrep -f "ssh -D 1080.*<PROXY_HOST>" >/dev/null 2>&1 && echo "  RUNNING" || echo "  NOT RUNNING"
  echo ""
  echo "=== API tunnel ==="
  pgrep -f "ssh -L 443:<TARGET_API_HOST>" >/dev/null 2>&1 && echo "  RUNNING" || echo "  NOT RUNNING"
}
proxy-fix() { bash ~/VPN/setup-proxy.sh; }
ZSHRC
source ~/.zshrc
```

**Important:** `<TARGET_API_HOST>` must be in `NO_PROXY` so that tool traffic goes through the SSH tunnel (via `/etc/hosts`) instead of through Squid.

### 7. Auto-start on boot (macOS launchd)

#### 7.1 — SOCKS5 tunnel (LaunchAgent — runs as user on login)

```bash
cat > ~/Library/LaunchAgents/com.proxy.socks-tunnel.plist << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.proxy.socks-tunnel</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/ssh</string>
        <string>-D</string>
        <string>1080</string>
        <string>-N</string>
        <string>-o</string>
        <string>ServerAliveInterval=15</string>
        <string>-o</string>
        <string>ServerAliveCountMax=3</string>
        <string>-o</string>
        <string>ExitOnForwardFailure=yes</string>
        <string>-o</string>
        <string>StrictHostKeyChecking=no</string>
        <string>-o</string>
        <string>ConnectTimeout=10</string>
        <string>-i</string>
        <string>$HOME/.ssh/id_ed25519</string>
        <string><SSH_USER>@<PROXY_HOST></string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardErrorPath</key>
    <string>$HOME/VPN/tunnel.log</string>
    <key>StandardOutPath</key>
    <string>$HOME/VPN/tunnel.log</string>
</dict>
</plist>
PLIST

launchctl unload ~/Library/LaunchAgents/com.proxy.socks-tunnel.plist 2>/dev/null || true
launchctl load ~/Library/LaunchAgents/com.proxy.socks-tunnel.plist
```

#### 7.2 — API tunnel (LaunchDaemon — runs as root on boot)

```bash
sudo tee /Library/LaunchDaemons/com.proxy.api-tunnel.plist >/dev/null << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.proxy.api-tunnel</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/ssh</string>
        <string>-L</string>
        <string>443:<TARGET_API_HOST>:443</string>
        <string>-N</string>
        <string>-o</string>
        <string>ServerAliveInterval=15</string>
        <string>-o</string>
        <string>ServerAliveCountMax=3</string>
        <string>-o</string>
        <string>ExitOnForwardFailure=yes</string>
        <string>-o</string>
        <string>StrictHostKeyChecking=no</string>
        <string>-o</string>
        <string>ConnectTimeout=10</string>
        <string>-i</string>
        <string>/Users/<LOCAL_USER>/.ssh/id_ed25519</string>
        <string><SSH_USER>@<PROXY_HOST></string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardErrorPath</key>
    <string>/Users/<LOCAL_USER>/VPN/api-tunnel.log</string>
    <key>StandardOutPath</key>
    <string>/Users/<LOCAL_USER>/VPN/api-tunnel.log</string>
</dict>
</plist>
PLIST

sudo launchctl unload /Library/LaunchDaemons/com.proxy.api-tunnel.plist 2>/dev/null || true
sudo launchctl load /Library/LaunchDaemons/com.proxy.api-tunnel.plist
```

### 8. PAC file for selective browser proxying (optional)

Save as `~/VPN/proxy.pac`:

```javascript
function FindProxyForURL(url, host) {
  // Domains that need the proxy — edit this list
  var proxyDomains = [
    "openai.com",
    "claude.ai",
    "anthropic.com",
    "chatgpt.com",
    "discord.com",
    "discord.gg",
    "discordapp.com",
    "linkedin.com",
    "cursor.sh",
    "cursor.com",
  ];

  for (var i = 0; i < proxyDomains.length; i++) {
    if (dnsDomainIs(host, proxyDomains[i])) {
      return "PROXY <PROXY_HOST>:3128";
    }
  }

  return "DIRECT";
}
```

To use PAC instead of system-wide SOCKS:

```bash
networksetup -setsocksfirewallproxystate "Ethernet" off
networksetup -setautoproxyurl "Ethernet" "file://$HOME/VPN/proxy.pac"
networksetup -setautoproxystate "Ethernet" on
```

### 9. Create diagnostic script — `~/VPN/diagnose.sh`

```bash
cat > ~/VPN/diagnose.sh << 'SCRIPT'
#!/bin/bash

# ============ CONFIGURATION — EDIT THESE ============
PROXY_HOST="<PROXY_HOST>"
SOCKS_PORT="1080"
SQUID_PORT="3128"
TARGET_API_HOST="<TARGET_API_HOST>"
# =====================================================

echo "============================================"
echo " Proxy Diagnostic — $(date)"
echo "============================================"
echo ""

echo "=== 1. SYSTEM PROXY SETTINGS ==="
for iface in "Ethernet" "Wi-Fi"; do
  echo ""
  echo "--- $iface ---"
  echo "SOCKS proxy:"
  networksetup -getsocksfirewallproxy "$iface" 2>/dev/null
  echo "PAC:"
  networksetup -getautoproxyurl "$iface" 2>/dev/null
done

echo ""
echo "=== 2. SSH TUNNELS ==="
pgrep -f "ssh -D $SOCKS_PORT" >/dev/null 2>&1 \
  && echo "  SOCKS5: RUNNING (PID: $(pgrep -f "ssh -D $SOCKS_PORT"))" \
  || echo "  SOCKS5: NOT RUNNING"
pgrep -f "ssh -L 443:$TARGET_API_HOST" >/dev/null 2>&1 \
  && echo "  API tunnel: RUNNING (PID: $(pgrep -f "ssh -L 443:$TARGET_API_HOST"))" \
  || echo "  API tunnel: NOT RUNNING"

echo ""
echo "=== 3. ENVIRONMENT VARIABLES ==="
echo "  HTTP_PROXY=$HTTP_PROXY"
echo "  HTTPS_PROXY=$HTTPS_PROXY"
echo "  NO_PROXY=$NO_PROXY"

echo ""
echo "=== 4. CONNECTIVITY ==="
echo -n "  Direct IP:     "; curl --noproxy '*' -s --max-time 5 https://ifconfig.me 2>&1 || echo "FAILED"
echo ""
echo -n "  SOCKS5 IP:     "; curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 https://ifconfig.me 2>&1 || echo "FAILED"
echo ""
echo -n "  Squid IP:      "; curl -x http://$PROXY_HOST:$SQUID_PORT -s --max-time 5 https://ifconfig.me 2>&1 || echo "FAILED"
echo ""
echo -n "  API tunnel:    "; curl --noproxy '*' -s --max-time 5 -o /dev/null -w "HTTP %{http_code}\n" https://$TARGET_API_HOST/v1/messages -H "x-api-key: test" -H "anthropic-version: 2023-06-01" 2>&1 || echo "FAILED"

echo ""
echo "=== 5. /etc/hosts ==="
grep "$TARGET_API_HOST" /etc/hosts 2>/dev/null || echo "  NO ENTRY for $TARGET_API_HOST"

echo ""
echo "============================================"
SCRIPT
chmod +x ~/VPN/diagnose.sh
```

---

## Client Setup — Windows

Requires **Windows 10 (1809+) or Windows 11** with built-in OpenSSH.

### 1. Verify OpenSSH is installed

Open PowerShell as Administrator:

```powershell
Get-WindowsCapability -Online | Where-Object Name -like 'OpenSSH.Client*'
# If not installed:
Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0
```

### 2. Generate SSH key

```powershell
ssh-keygen -t ed25519 -f "$env:USERPROFILE\.ssh\id_ed25519" -N '""'
```

### 3. Copy key to server

```powershell
type "$env:USERPROFILE\.ssh\id_ed25519.pub" | ssh <SSH_USER>@<PROXY_HOST> "mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys"
```

Verify:

```powershell
ssh -i "$env:USERPROFILE\.ssh\id_ed25519" <SSH_USER>@<PROXY_HOST> "echo OK"
```

### 4. Create working directory

```powershell
New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\VPN"
```

### 5. Create master setup script — `%USERPROFILE%\VPN\setup-proxy.ps1`

```powershell
# ============ CONFIGURATION — EDIT THESE ============
$PROXY_HOST     = "<PROXY_HOST>"
$SSH_USER       = "<SSH_USER>"
$SQUID_PORT     = "3128"
$SOCKS_PORT     = "1080"
$SSH_KEY        = "$env:USERPROFILE\.ssh\id_ed25519"
$TARGET_API_HOST = "<TARGET_API_HOST>"
# =====================================================

Write-Host "======================================" -ForegroundColor Cyan
Write-Host " Proxy Setup — $(Get-Date -Format 'HH:mm:ss')"
Write-Host "======================================" -ForegroundColor Cyan
Write-Host ""

# --- Step 1: Kill existing tunnels ---
Get-Process ssh -ErrorAction SilentlyContinue | Where-Object {
    $_.CommandLine -match "ssh -D $SOCKS_PORT" -or $_.CommandLine -match "ssh -L 443:$TARGET_API_HOST"
} | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1

# --- Step 2: Start SOCKS5 tunnel ---
Write-Host "=== 1. SOCKS5 tunnel (browsers) ===" -ForegroundColor Yellow
Start-Process -NoNewWindow -FilePath "ssh" -ArgumentList @(
    "-D", $SOCKS_PORT,
    "-N",
    "-o", "ServerAliveInterval=15",
    "-o", "ServerAliveCountMax=3",
    "-o", "ExitOnForwardFailure=yes",
    "-o", "StrictHostKeyChecking=no",
    "-o", "ConnectTimeout=10",
    "-i", $SSH_KEY,
    "$SSH_USER@$PROXY_HOST"
)
Write-Host "  RUNNING on localhost:$SOCKS_PORT"
Write-Host ""

# --- Step 3: Start API tunnel (requires Admin) ---
Write-Host "=== 2. Direct tunnel for $TARGET_API_HOST ===" -ForegroundColor Yellow
Start-Process -NoNewWindow -FilePath "ssh" -ArgumentList @(
    "-L", "443:${TARGET_API_HOST}:443",
    "-N",
    "-o", "ServerAliveInterval=15",
    "-o", "ServerAliveCountMax=3",
    "-o", "ExitOnForwardFailure=yes",
    "-o", "StrictHostKeyChecking=no",
    "-o", "ConnectTimeout=10",
    "-i", $SSH_KEY,
    "$SSH_USER@$PROXY_HOST"
)
Write-Host "  RUNNING: localhost:443 -> ${TARGET_API_HOST}:443"

# --- Step 4: Add hosts entry if missing ---
$hostsFile = "$env:SystemRoot\System32\drivers\etc\hosts"
$hostsContent = Get-Content $hostsFile -ErrorAction SilentlyContinue
if ($hostsContent -notmatch [regex]::Escape($TARGET_API_HOST)) {
    Add-Content -Path $hostsFile -Value "127.0.0.1 $TARGET_API_HOST"
    Write-Host "  Added $TARGET_API_HOST to hosts file"
}
Write-Host ""

# --- Step 5: Set system proxy (SOCKS5 for browsers) ---
Write-Host "=== 3. System proxy (SOCKS5) ===" -ForegroundColor Yellow
$regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
Set-ItemProperty -Path $regPath -Name ProxyEnable -Value 1
Set-ItemProperty -Path $regPath -Name ProxyServer -Value "socks=127.0.0.1:$SOCKS_PORT"
Set-ItemProperty -Path $regPath -Name ProxyOverride -Value "localhost;127.0.0.1;*.local;192.168.*;10.*"
Write-Host "  System SOCKS proxy enabled"
Write-Host ""

# --- Step 6: Set environment variables for terminal tools ---
Write-Host "=== 4. Terminal proxy env vars ===" -ForegroundColor Yellow
[Environment]::SetEnvironmentVariable("HTTP_PROXY", "http://${PROXY_HOST}:${SQUID_PORT}", "User")
[Environment]::SetEnvironmentVariable("HTTPS_PROXY", "http://${PROXY_HOST}:${SQUID_PORT}", "User")
[Environment]::SetEnvironmentVariable("NO_PROXY", "localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,$TARGET_API_HOST", "User")
# Also set for current session
$env:HTTP_PROXY  = "http://${PROXY_HOST}:${SQUID_PORT}"
$env:HTTPS_PROXY = "http://${PROXY_HOST}:${SQUID_PORT}"
$env:NO_PROXY    = "localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,$TARGET_API_HOST"
Write-Host "  Environment variables set"
Write-Host ""

# --- Verify ---
Write-Host "=== 5. Verify ===" -ForegroundColor Yellow
Write-Host -NoNewline "  SOCKS tunnel: "
try { (Invoke-WebRequest -Proxy "socks5://127.0.0.1:$SOCKS_PORT" -Uri "https://ifconfig.me" -TimeoutSec 5).Content } catch { "FAILED" }
Write-Host -NoNewline "  Squid: "
try { (Invoke-WebRequest -Proxy "http://${PROXY_HOST}:${SQUID_PORT}" -Uri "https://ifconfig.me" -TimeoutSec 5).Content } catch { "FAILED" }
Write-Host ""

Write-Host "======================================" -ForegroundColor Cyan
Write-Host " Done. RESTART YOUR BROWSER."
Write-Host "======================================" -ForegroundColor Cyan
```

### 6. Create SOCKS tunnel script — `%USERPROFILE%\VPN\socks-tunnel.ps1`

```powershell
# ============ CONFIGURATION — EDIT THESE ============
$PROXY_HOST = "<PROXY_HOST>"
$SSH_USER   = "<SSH_USER>"
$SOCKS_PORT = "1080"
$SSH_KEY    = "$env:USERPROFILE\.ssh\id_ed25519"
# =====================================================

# Kill existing
Get-Process ssh -ErrorAction SilentlyContinue | Where-Object {
    $_.CommandLine -match "ssh -D $SOCKS_PORT"
} | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1

Write-Host "Starting SOCKS5 tunnel..."
Start-Process -NoNewWindow -FilePath "ssh" -ArgumentList @(
    "-D", $SOCKS_PORT, "-N",
    "-o", "ServerAliveInterval=15",
    "-o", "ServerAliveCountMax=3",
    "-o", "ExitOnForwardFailure=yes",
    "-o", "StrictHostKeyChecking=no",
    "-o", "ConnectTimeout=10",
    "-i", $SSH_KEY,
    "$SSH_USER@$PROXY_HOST"
)

Start-Sleep -Seconds 2
$tunnel = Get-Process ssh -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match "ssh -D $SOCKS_PORT" }
if ($tunnel) { Write-Host "SOCKS5 running on localhost:$SOCKS_PORT" }
else         { Write-Host "FAILED"; exit 1 }
```

### 7. Start/stop helper scripts

#### `%USERPROFILE%\VPN\proxy-start.bat` (double-click to start)

```batch
@echo off
echo Starting proxy...
powershell -ExecutionPolicy Bypass -File "%USERPROFILE%\VPN\setup-proxy.ps1"
pause
```

#### `%USERPROFILE%\VPN\proxy-stop.ps1`

```powershell
# ============ CONFIGURATION — EDIT THESE ============
$PROXY_HOST      = "<PROXY_HOST>"
$TARGET_API_HOST = "<TARGET_API_HOST>"
# =====================================================

Write-Host "Stopping proxy..." -ForegroundColor Yellow

# Kill SSH tunnels
Get-Process ssh -ErrorAction SilentlyContinue | Where-Object {
    $_.CommandLine -match $PROXY_HOST
} | Stop-Process -Force -ErrorAction SilentlyContinue
Write-Host "  SSH tunnels stopped"

# Disable system proxy
$regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
Set-ItemProperty -Path $regPath -Name ProxyEnable -Value 0
Write-Host "  System proxy disabled"

# Remove env vars
[Environment]::SetEnvironmentVariable("HTTP_PROXY", $null, "User")
[Environment]::SetEnvironmentVariable("HTTPS_PROXY", $null, "User")
[Environment]::SetEnvironmentVariable("NO_PROXY", $null, "User")
Remove-Item Env:\HTTP_PROXY -ErrorAction SilentlyContinue
Remove-Item Env:\HTTPS_PROXY -ErrorAction SilentlyContinue
Remove-Item Env:\NO_PROXY -ErrorAction SilentlyContinue
Write-Host "  Environment variables cleared"

Write-Host ""
Write-Host "Proxy OFF. Restart browser." -ForegroundColor Green
```

#### `%USERPROFILE%\VPN\proxy-stop.bat` (double-click to stop)

```batch
@echo off
echo Stopping proxy...
powershell -ExecutionPolicy Bypass -File "%USERPROFILE%\VPN\proxy-stop.ps1"
pause
```

### 8. Auto-start on boot (Windows Task Scheduler)

Run in PowerShell as Administrator:

#### SOCKS5 tunnel auto-start

```powershell
$action = New-ScheduledTaskAction -Execute "ssh" -Argument "-D 1080 -N -o ServerAliveInterval=15 -o ServerAliveCountMax=3 -o ExitOnForwardFailure=yes -o StrictHostKeyChecking=no -o ConnectTimeout=10 -i `"$env:USERPROFILE\.ssh\id_ed25519`" <SSH_USER>@<PROXY_HOST>"
$trigger = New-ScheduledTaskTrigger -AtLogOn
$settings = New-ScheduledTaskSettingsSet -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit (New-TimeSpan -Days 365)
Register-ScheduledTask -TaskName "ProxySOCKS5Tunnel" -Action $action -Trigger $trigger -Settings $settings -Description "SOCKS5 SSH tunnel for browser proxy"
```

#### API tunnel auto-start (requires SYSTEM/Admin)

```powershell
$action = New-ScheduledTaskAction -Execute "ssh" -Argument "-L 443:<TARGET_API_HOST>:443 -N -o ServerAliveInterval=15 -o ServerAliveCountMax=3 -o ExitOnForwardFailure=yes -o StrictHostKeyChecking=no -o ConnectTimeout=10 -i `"C:\Users\<LOCAL_USER>\.ssh\id_ed25519`" <SSH_USER>@<PROXY_HOST>"
$trigger = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit (New-TimeSpan -Days 365)
Register-ScheduledTask -TaskName "ProxyAPITunnel" -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Description "API SSH tunnel"
```

### 9. Diagnostic script — `%USERPROFILE%\VPN\diagnose.ps1`

```powershell
# ============ CONFIGURATION — EDIT THESE ============
$PROXY_HOST      = "<PROXY_HOST>"
$SOCKS_PORT      = "1080"
$SQUID_PORT      = "3128"
$TARGET_API_HOST = "<TARGET_API_HOST>"
# =====================================================

Write-Host "============================================" -ForegroundColor Cyan
Write-Host " Proxy Diagnostic — $(Get-Date)"
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "=== 1. SSH TUNNELS ===" -ForegroundColor Yellow
$socks = Get-Process ssh -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match "ssh -D $SOCKS_PORT" }
$api   = Get-Process ssh -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match "ssh -L 443:$TARGET_API_HOST" }
Write-Host "  SOCKS5: $(if ($socks) { 'RUNNING (PID: ' + $socks.Id + ')' } else { 'NOT RUNNING' })"
Write-Host "  API tunnel: $(if ($api) { 'RUNNING (PID: ' + $api.Id + ')' } else { 'NOT RUNNING' })"

Write-Host ""
Write-Host "=== 2. ENVIRONMENT ===" -ForegroundColor Yellow
Write-Host "  HTTP_PROXY=$env:HTTP_PROXY"
Write-Host "  HTTPS_PROXY=$env:HTTPS_PROXY"
Write-Host "  NO_PROXY=$env:NO_PROXY"

Write-Host ""
Write-Host "=== 3. SYSTEM PROXY ===" -ForegroundColor Yellow
$regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
$enabled = (Get-ItemProperty -Path $regPath).ProxyEnable
$server  = (Get-ItemProperty -Path $regPath).ProxyServer
Write-Host "  Enabled: $enabled"
Write-Host "  Server: $server"

Write-Host ""
Write-Host "=== 4. HOSTS FILE ===" -ForegroundColor Yellow
$hostsEntry = Select-String -Path "$env:SystemRoot\System32\drivers\etc\hosts" -Pattern $TARGET_API_HOST -ErrorAction SilentlyContinue
Write-Host "  $(if ($hostsEntry) { $hostsEntry.Line } else { 'NO ENTRY for ' + $TARGET_API_HOST })"

Write-Host ""
Write-Host "=== 5. CONNECTIVITY ===" -ForegroundColor Yellow
Write-Host -NoNewline "  Direct IP: "
try { (Invoke-WebRequest -Uri "https://ifconfig.me" -TimeoutSec 5 -NoProxy).Content.Trim() } catch { "FAILED" }
Write-Host ""
Write-Host -NoNewline "  Squid IP:  "
try { (Invoke-WebRequest -Proxy "http://${PROXY_HOST}:${SQUID_PORT}" -Uri "https://ifconfig.me" -TimeoutSec 5).Content.Trim() } catch { "FAILED" }
Write-Host ""

Write-Host ""
Write-Host "============================================" -ForegroundColor Cyan
```

---

## Verification

After setup, run these tests on the client machine.

### macOS

```bash
# 1. Check all services are running
proxy-status

# 2. SOCKS5 tunnel (what browsers use)
curl --socks5-hostname 127.0.0.1:1080 -s https://ifconfig.me
# Expected: Proxy server IP

# 3. Squid (what terminal tools use)
curl -x http://<PROXY_HOST>:3128 -s https://ifconfig.me
# Expected: Proxy server IP

# 4. API tunnel
curl --noproxy '*' -s -o /dev/null -w "HTTP %{http_code}\n" \
  https://<TARGET_API_HOST>/v1/messages \
  -H "x-api-key: test" -H "anthropic-version: 2023-06-01"
# Expected: HTTP 401 or HTTP 405 (means API is reachable)

# 5. Direct (no proxy)
curl --noproxy '*' -s https://ifconfig.me
# Expected: Client's real IP (not the proxy IP)

# 6. Full diagnostic
bash ~/VPN/diagnose.sh
```

### Windows (PowerShell)

```powershell
# 1. Check tunnels
Get-Process ssh

# 2. Squid
(Invoke-WebRequest -Proxy "http://<PROXY_HOST>:3128" -Uri "https://ifconfig.me" -TimeoutSec 5).Content
# Expected: Proxy server IP

# 3. Direct
(Invoke-WebRequest -Uri "https://ifconfig.me" -TimeoutSec 5 -NoProxy).Content
# Expected: Client's real IP

# 4. Full diagnostic
powershell -File "$env:USERPROFILE\VPN\diagnose.ps1"
```

Open a browser and visit `https://ifconfig.me` — should show the proxy server IP.

---

## Start / Stop / Status Commands

### macOS

| Action | Command |
|--------|---------|
| **Full start** (all 3 paths) | `bash ~/VPN/setup-proxy.sh` (requires sudo) |
| **Start SOCKS5 only** | `tunnel-start` |
| **Stop SOCKS5 only** | `tunnel-stop` |
| **Stop everything** | `pkill -f "ssh -D 1080"; sudo pkill -f "ssh -L 443:<TARGET_API_HOST>"` |
| **Disable system proxy** | `for i in Ethernet Wi-Fi; do networksetup -setsocksfirewallproxystate "$i" off; done` |
| **Enable terminal proxy** | `proxy-on` |
| **Disable terminal proxy** | `proxy-off` |
| **Check status** | `proxy-status` |
| **Full diagnostic** | `bash ~/VPN/diagnose.sh` |

### Windows

| Action | Command |
|--------|---------|
| **Full start** | Double-click `proxy-start.bat` (run as Admin for API tunnel) |
| **Stop everything** | Double-click `proxy-stop.bat` |
| **Start SOCKS5 only** | `powershell -File "$env:USERPROFILE\VPN\socks-tunnel.ps1"` |
| **Stop all tunnels** | `Get-Process ssh \| Stop-Process -Force` |
| **Check status** | `powershell -File "$env:USERPROFILE\VPN\diagnose.ps1"` |
| **Enable terminal proxy** | `$env:HTTP_PROXY="http://<PROXY_HOST>:3128"; $env:HTTPS_PROXY="http://<PROXY_HOST>:3128"` |
| **Disable terminal proxy** | `Remove-Item Env:\HTTP_PROXY; Remove-Item Env:\HTTPS_PROXY` |

---

## Troubleshooting

### Common — Both Platforms

| Problem | Check | Fix |
|---------|-------|-----|
| Browser shows real IP | System proxy not set, or browser not restarted | Re-run setup script, restart browser |
| Terminal tools can't reach blocked sites | `echo $HTTP_PROXY` (mac) or `echo $env:HTTP_PROXY` (win) empty | Run `proxy-on` / re-run setup |
| API tool hangs | API tunnel not running | Re-run setup script |
| SSH tunnel won't start | SSH key not authorized on server | Re-run `ssh-copy-id` / copy key |
| Squid connection refused | Client IP not whitelisted | Add IP to Squid ACL on server, run `squid -k reconfigure` |
| Squid down | Server issue | SSH to server: `systemctl restart squid` |

### macOS-Specific

| Problem | Fix |
|---------|-----|
| `networksetup` fails | Must run from Terminal.app (not IDE integrated terminal) |
| Port 443 tunnel needs sudo | Normal — port 443 is privileged |
| Tunnels die after sleep | Auto-start via launchd should recover; if not, run `proxy-fix` |

### Windows-Specific

| Problem | Fix |
|---------|-----|
| `ssh` not found | Install OpenSSH: `Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0` |
| Port 443 access denied | Run PowerShell as Administrator |
| Hosts file edit blocked | Run as Administrator |
| Task Scheduler task not starting | Check task history in Task Scheduler GUI; ensure SSH key path is correct |
| Proxy settings don't apply to browser | Restart browser; some browsers (Firefox) have their own proxy settings |

### Server-Side

```bash
# Check Squid status
systemctl status squid

# Restart Squid
systemctl restart squid

# View Squid logs
tail -f /var/log/squid/access.log

# Add new client IP
# Edit /etc/squid/squid.conf, add: acl allowed_clients src <NEW_IP>
squid -k reconfigure

# Check if port 3128 is listening
ss -tlnp | grep 3128
```

### Full Reset

#### macOS

```bash
# Stop tunnels
pkill -f "ssh -D 1080"
sudo pkill -f "ssh -L 443:<TARGET_API_HOST>"

# Unload auto-start
launchctl unload ~/Library/LaunchAgents/com.proxy.socks-tunnel.plist 2>/dev/null
sudo launchctl unload /Library/LaunchDaemons/com.proxy.api-tunnel.plist 2>/dev/null

# Remove auto-start files
rm ~/Library/LaunchAgents/com.proxy.socks-tunnel.plist
sudo rm /Library/LaunchDaemons/com.proxy.api-tunnel.plist

# Disable system proxy
for iface in "Ethernet" "Wi-Fi"; do
  networksetup -setsocksfirewallproxystate "$iface" off
done

# Remove hosts entry
sudo sed -i '' '/<TARGET_API_HOST>/d' /etc/hosts

# Clear env vars
unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy NO_PROXY no_proxy
# Then remove proxy lines from ~/.zshrc
```

#### Windows (PowerShell as Admin)

```powershell
# Stop tunnels
Get-Process ssh -ErrorAction SilentlyContinue | Stop-Process -Force

# Remove scheduled tasks
Unregister-ScheduledTask -TaskName "ProxySOCKS5Tunnel" -Confirm:$false -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName "ProxyAPITunnel" -Confirm:$false -ErrorAction SilentlyContinue

# Disable system proxy
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -Name ProxyEnable -Value 0

# Remove hosts entry
$hosts = Get-Content "$env:SystemRoot\System32\drivers\etc\hosts"
$hosts | Where-Object { $_ -notmatch "<TARGET_API_HOST>" } | Set-Content "$env:SystemRoot\System32\drivers\etc\hosts"

# Remove env vars
[Environment]::SetEnvironmentVariable("HTTP_PROXY", $null, "User")
[Environment]::SetEnvironmentVariable("HTTPS_PROXY", $null, "User")
[Environment]::SetEnvironmentVariable("NO_PROXY", $null, "User")
```
