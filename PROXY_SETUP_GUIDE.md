# macOS Proxy Setup — Complete Guide

Run every step in order. After completion, the proxy works automatically on reboot for all users.

## Server Details

| Item | Value |
|---|---|
| Proxy server IP | `<PROXY_SERVER_IP>` |
| Squid port | `3128` |
| SSH user | `root` |
| SSH password | `<SSH_PASSWORD>` |
| WireGuard port | `51820` (blocked by ISP, do not use) |

## Architecture

Three proxy paths, each solving a specific limitation:

```
Browsers    → SOCKS5 tunnel (localhost:1080) → SSH → Proxy Server → Internet
Claude Code → SSH port forward (localhost:443) → SSH → Proxy Server → api.anthropic.com
Terminal    → Squid HTTP proxy (<PROXY_SERVER_IP>:3128) → Proxy Server → Internet
```

Why three paths:
- **SOCKS5 tunnel** is fast for browsers (no per-connection overhead), but Node.js apps ignore it
- **Squid HTTP proxy** works for all terminal tools, but breaks streaming APIs on the second request (connection reuse bug)
- **Direct SSH tunnel** for api.anthropic.com bypasses Squid entirely, fixing Claude Code

## Step 1: Generate SSH Key

```bash
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N ""
```

## Step 2: Copy Key to Server

```bash
ssh-copy-id -i ~/.ssh/id_ed25519 root@<PROXY_SERVER_IP>
```

Password: `<SSH_PASSWORD>`

Verify passwordless login works:

```bash
ssh -i ~/.ssh/id_ed25519 root@<PROXY_SERVER_IP> echo "OK"
```

## Step 3: Create VPN Directory

```bash
mkdir -p ~/VPN
```

## Step 4: Create Scripts

### 4.1 — ~/VPN/setup-proxy.sh

```bash
cat > ~/VPN/setup-proxy.sh << 'SCRIPT'
#!/bin/bash
set -e

PROXY_HOST="<PROXY_SERVER_IP>"
SQUID_PORT="3128"
SOCKS_PORT="1080"
SSH_KEY="$HOME/.ssh/id_ed25519"
INTERFACES=("Ethernet" "Wi-Fi")
BYPASS=("localhost" "127.0.0.1" "*.local" "192.168.0.0/16" "10.0.0.0/8" "172.16.0.0/12")

echo "======================================"
echo " Proxy Setup — $(date '+%H:%M:%S')"
echo "======================================"
echo ""

# --- SOCKS5 tunnel (browsers) ---
echo "=== 1. SOCKS5 tunnel (browsers) ==="
pkill -f "ssh -D $SOCKS_PORT.*$PROXY_HOST" 2>/dev/null && sleep 1 || true
ssh -D $SOCKS_PORT -N -f \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -o StrictHostKeyChecking=no \
  -o ConnectTimeout=10 \
  -i "$SSH_KEY" \
  root@$PROXY_HOST
echo "  RUNNING on localhost:$SOCKS_PORT"
echo ""

# --- Direct tunnel for api.anthropic.com (Claude Code) ---
echo "=== 2. Direct tunnel for api.anthropic.com ==="
sudo pkill -f "ssh -L 443:api.anthropic.com" 2>/dev/null && sleep 1 || true
sudo ssh -L 443:api.anthropic.com:443 -N -f \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -o StrictHostKeyChecking=no \
  -o ConnectTimeout=10 \
  -i "$SSH_KEY" \
  root@$PROXY_HOST
echo "  RUNNING: localhost:443 → api.anthropic.com:443"

if ! grep -q "api.anthropic.com" /etc/hosts; then
  echo "127.0.0.1 api.anthropic.com" | sudo tee -a /etc/hosts >/dev/null
fi
echo "  /etc/hosts: $(grep 'api.anthropic.com' /etc/hosts)"
echo ""

# --- System proxy for browsers ---
echo "=== 3. Browser proxy (SOCKS5 on both interfaces) ==="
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

# --- Verify ---
echo "=== 4. Verify ==="
echo -n "  SOCKS tunnel (browsers): "
curl --socks5-hostname 127.0.0.1:$SOCKS_PORT -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"
echo ""
echo -n "  Anthropic tunnel (Claude Code): "
curl --noproxy '*' -s --max-time 5 -o /dev/null -w "HTTP %{http_code} in %{time_total}s\n" \
  https://api.anthropic.com/v1/messages \
  -H "x-api-key: test" -H "anthropic-version: 2023-06-01" 2>&1 || echo "FAILED"
echo -n "  Squid (terminal tools): "
curl -x http://$PROXY_HOST:$SQUID_PORT -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"
echo ""
echo ""
echo "======================================"
echo " Done. RESTART YOUR BROWSER."
echo "======================================"
SCRIPT
chmod +x ~/VPN/setup-proxy.sh
```

### 4.2 — ~/VPN/socks-tunnel.sh

```bash
cat > ~/VPN/socks-tunnel.sh << 'SCRIPT'
#!/bin/bash
PROXY_HOST="<PROXY_SERVER_IP>"
SOCKS_PORT="1080"
pkill -f "ssh -D $SOCKS_PORT.*$PROXY_HOST" 2>/dev/null
sleep 1
echo "Starting SOCKS5 tunnel..."
ssh -D $SOCKS_PORT -N -f \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -o StrictHostKeyChecking=no \
  -o ConnectTimeout=10 \
  root@$PROXY_HOST
pgrep -f "ssh -D $SOCKS_PORT.*$PROXY_HOST" >/dev/null 2>&1 && echo "SOCKS5 running on localhost:$SOCKS_PORT" || echo "FAILED"
SCRIPT
chmod +x ~/VPN/socks-tunnel.sh
```

## Step 5: Configure Shell

```bash
cat > ~/.zshrc << 'ZSHRC'

eval "$(/opt/homebrew/bin/brew shellenv zsh)"

# Remote proxy — Squid for general terminal tools
export HTTP_PROXY="http://<PROXY_SERVER_IP>:3128"
export HTTPS_PROXY="http://<PROXY_SERVER_IP>:3128"
export http_proxy="http://<PROXY_SERVER_IP>:3128"
export https_proxy="http://<PROXY_SERVER_IP>:3128"
export NO_PROXY="localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,api.anthropic.com"
export no_proxy="localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,api.anthropic.com"

tunnel-start() { bash ~/VPN/socks-tunnel.sh; }
tunnel-stop() { pkill -f "ssh -D 1080.*<PROXY_SERVER_IP>" 2>/dev/null && echo "Tunnel stopped." || echo "No tunnel running."; }
proxy-off() { unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy; echo "Proxy OFF"; }
proxy-on() {
  export HTTP_PROXY="http://<PROXY_SERVER_IP>:3128"
  export HTTPS_PROXY="http://<PROXY_SERVER_IP>:3128"
  export http_proxy="http://<PROXY_SERVER_IP>:3128"
  export https_proxy="http://<PROXY_SERVER_IP>:3128"
  echo "Proxy ON"
}
proxy-status() {
  echo "=== Terminal (Squid) ==="
  [ -n "$HTTP_PROXY" ] && echo "  ON: $HTTP_PROXY" || echo "  OFF"
  echo ""
  echo "=== SOCKS5 tunnel (browsers) ==="
  pgrep -f "ssh -D 1080.*<PROXY_SERVER_IP>" >/dev/null 2>&1 && echo "  RUNNING" || echo "  NOT RUNNING"
  echo ""
  echo "=== Anthropic tunnel (Claude Code) ==="
  pgrep -f "ssh -L 443:api.anthropic.com" >/dev/null 2>&1 && echo "  RUNNING" || echo "  NOT RUNNING"
}
proxy-fix() { bash ~/VPN/setup-proxy.sh; }
ZSHRC
source ~/.zshrc
```

**Important**: `api.anthropic.com` is in `NO_PROXY` so Claude Code connects directly to it (hitting the SSH tunnel via /etc/hosts) instead of going through Squid.

## Step 6: Install Auto-Start

### 6.1 — SOCKS5 tunnel (LaunchAgent — runs as user on login)

```bash
cat > ~/Library/LaunchAgents/com.proxy.socks-tunnel.plist << 'PLIST'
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
        <string>SSH_KEY_PLACEHOLDER</string>
        <string>root@<PROXY_SERVER_IP></string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardErrorPath</key>
    <string>LOG_PLACEHOLDER/tunnel.log</string>
    <key>StandardOutPath</key>
    <string>LOG_PLACEHOLDER/tunnel.log</string>
</dict>
</plist>
PLIST

# Replace placeholders with actual paths
sed -i '' "s|SSH_KEY_PLACEHOLDER|$HOME/.ssh/id_ed25519|g" ~/Library/LaunchAgents/com.proxy.socks-tunnel.plist
sed -i '' "s|LOG_PLACEHOLDER|$HOME/VPN|g" ~/Library/LaunchAgents/com.proxy.socks-tunnel.plist

launchctl unload ~/Library/LaunchAgents/com.proxy.socks-tunnel.plist 2>/dev/null || true
launchctl load ~/Library/LaunchAgents/com.proxy.socks-tunnel.plist
```

### 6.2 — Anthropic tunnel (LaunchDaemon — runs as root on boot)

```bash
sudo tee /Library/LaunchDaemons/com.proxy.anthropic-tunnel.plist >/dev/null << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.proxy.anthropic-tunnel</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/ssh</string>
        <string>-L</string>
        <string>443:api.anthropic.com:443</string>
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
        <string>root@<PROXY_SERVER_IP></string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardErrorPath</key>
    <string>$HOME/VPN/anthropic-tunnel.log</string>
    <key>StandardOutPath</key>
    <string>$HOME/VPN/anthropic-tunnel.log</string>
</dict>
</plist>
PLIST

sudo launchctl unload /Library/LaunchDaemons/com.proxy.anthropic-tunnel.plist 2>/dev/null || true
sudo launchctl load /Library/LaunchDaemons/com.proxy.anthropic-tunnel.plist
```

## Step 7: Run Full Setup

```bash
bash ~/VPN/setup-proxy.sh
```

Requires sudo. Restart browser after.

## Step 8: Verify

```bash
proxy-status
```

Expected output:
```
=== Terminal (Squid) ===
  ON: http://<PROXY_SERVER_IP>:3128

=== SOCKS5 tunnel (browsers) ===
  RUNNING

=== Anthropic tunnel (Claude Code) ===
  RUNNING
```

Test each path:

```bash
# Terminal tools via Squid
curl -s https://ifconfig.me
# Should show: <PROXY_SERVER_IP>

# SOCKS5 tunnel (what browsers use)
curl --socks5-hostname 127.0.0.1:1080 -s https://ifconfig.me
# Should show: <PROXY_SERVER_IP>

# Anthropic tunnel (what Claude Code uses)
curl --noproxy '*' -s -o /dev/null -w "HTTP %{http_code}\n" https://api.anthropic.com/v1/messages -H "x-api-key: test" -H "anthropic-version: 2023-06-01"
# Should show: HTTP 405 (means API is reachable)

# Direct (no proxy, for comparison)
curl --noproxy '*' -s https://ifconfig.me
# Should show: your local IP (<CLIENT_IP_3>)
```

Open browser and check `https://2ip.ru` — should show proxy server IP.

Run `claude` in terminal, send multiple messages — should all respond.

## Troubleshooting

### Claude Code hangs or doesn't respond

```bash
# Check tunnel
pgrep -f "ssh -L 443:api.anthropic.com" || echo "DEAD — run: bash ~/VPN/setup-proxy.sh"

# Check /etc/hosts
grep anthropic /etc/hosts
# Must show: 127.0.0.1 api.anthropic.com

# Check NO_PROXY includes api.anthropic.com
echo $NO_PROXY | grep -q anthropic && echo "OK" || echo "MISSING — source ~/.zshrc"
```

### Browser not loading pages

1. Restart browser (Cmd+Q, reopen)
2. Check tunnel: `pgrep -f "ssh -D 1080" || tunnel-start`
3. Check system proxy: `networksetup -getsocksfirewallproxy "Ethernet"`

### Terminal tools can't reach blocked sites

```bash
echo $HTTP_PROXY  # Should show http://<PROXY_SERVER_IP>:3128
curl -x http://<PROXY_SERVER_IP>:3128 -s https://ifconfig.me  # Should show proxy server IP
```

### Squid down on server

```bash
ssh root@<PROXY_SERVER_IP> 'systemctl status squid'
ssh root@<PROXY_SERVER_IP> 'systemctl restart squid'
```

### New IP not whitelisted in Squid

```bash
curl --noproxy '*' -s https://ifconfig.me  # Get current public IP
ssh root@<PROXY_SERVER_IP> "sed -i 's/acl allowed_clients src .*/& NEW_IP/' /etc/squid/squid.conf && squid -k reconfigure"
```

### Full reset (remove everything)

```bash
# Stop tunnels
pkill -f "ssh -D 1080.*<PROXY_SERVER_IP>"
sudo pkill -f "ssh -L 443:api.anthropic.com"

# Unload launch items
launchctl unload ~/Library/LaunchAgents/com.proxy.socks-tunnel.plist 2>/dev/null
sudo launchctl unload /Library/LaunchDaemons/com.proxy.anthropic-tunnel.plist 2>/dev/null

# Remove launch items
rm ~/Library/LaunchAgents/com.proxy.socks-tunnel.plist
sudo rm /Library/LaunchDaemons/com.proxy.anthropic-tunnel.plist

# Disable system proxy
for iface in "Ethernet" "Wi-Fi"; do
  networksetup -setsocksfirewallproxystate "$iface" off
done

# Remove /etc/hosts entry
sudo sed -i '' '/api.anthropic.com/d' /etc/hosts

# Remove proxy env vars from shell
unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy NO_PROXY no_proxy
# Then edit ~/.zshrc to remove proxy lines
```

## Whitelisted IPs on Squid Server

| Machine | IP |
|---|---|
| Client 1 | `<CLIENT_IP_1>` |
| Client 2 | `<CLIENT_IP_2>` |
| macOS client | `<CLIENT_IP_3>` |

## Key Files

| File | Purpose |
|---|---|
| `~/.zshrc` | Proxy env vars + helper commands |
| `~/VPN/setup-proxy.sh` | Master setup (all three proxy paths) |
| `~/VPN/socks-tunnel.sh` | Restart SOCKS5 tunnel |
| `/etc/hosts` | `127.0.0.1 api.anthropic.com` |
| `~/Library/LaunchAgents/com.proxy.socks-tunnel.plist` | Auto-start SOCKS5 on login |
| `/Library/LaunchDaemons/com.proxy.anthropic-tunnel.plist` | Auto-start Anthropic tunnel on boot |
| `~/.ssh/id_ed25519` | SSH key for passwordless access |
| `~/VPN/tunnel.log` | SOCKS5 tunnel log |
| `~/VPN/anthropic-tunnel.log` | Anthropic tunnel log |

## Known Limitations

- **Squid breaks Claude Code streaming** on the second message (connection reuse bug). That's why the direct SSH tunnel exists for api.anthropic.com.
- **Node.js ignores ALL_PROXY with SOCKS5**, so Claude Code can't use the SOCKS5 tunnel directly.
- **networksetup commands fail in Cursor's sandbox**. Always run `setup-proxy.sh` from Terminal.app, not from Cursor's integrated terminal.
- **Browser must be restarted** (Cmd+Q, reopen) after any proxy setting change.
- **WireGuard (UDP) is blocked** by the ISP. Do not attempt VPN setup.
- **Squid is slow for browsing** (~15x overhead). That's why browsers use the SOCKS5 tunnel instead.
