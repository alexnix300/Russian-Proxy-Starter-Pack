#!/bin/bash
set -e
cd "$(dirname "$0")"

echo "============================================"
echo "  Proxy Setup — macOS Installer"
echo "============================================"
echo ""

# --- Gather config ---
read -p "Proxy server IP or hostname: " PROXY_HOST
read -p "SSH username [root]: " SSH_USER
SSH_USER="${SSH_USER:-root}"
read -p "Target API host to tunnel [api.anthropic.com]: " TARGET_API_HOST
TARGET_API_HOST="${TARGET_API_HOST:-api.anthropic.com}"
SSH_KEY="$HOME/.ssh/id_ed25519"

echo ""
echo "Configuration:"
echo "  Server:    $SSH_USER@$PROXY_HOST"
echo "  API host:  $TARGET_API_HOST"
echo "  SSH key:   $SSH_KEY"
echo ""

# --- 1. SSH key ---
echo "=== 1. SSH Key ==="
if [ -f "$SSH_KEY" ]; then
  echo "  Key exists: $SSH_KEY"
else
  echo "  Generating SSH key..."
  ssh-keygen -t ed25519 -f "$SSH_KEY" -N ""
fi
echo ""

echo "  Copying key to server (enter server password when prompted)..."
ssh-copy-id -i "$SSH_KEY" "${SSH_USER}@${PROXY_HOST}" || {
  echo "  [!] ssh-copy-id failed. Copy manually:"
  echo "      cat $SSH_KEY.pub | ssh ${SSH_USER}@${PROXY_HOST} 'mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys'"
}
echo ""

# --- 2. Create ~/VPN directory ---
echo "=== 2. Creating ~/VPN ==="
mkdir -p ~/VPN
echo "  Done."
echo ""

# --- 3. Generate .command files ---
echo "=== 3. Generating launcher scripts ==="

# --- Proxy START ---
cat > ~/VPN/"Proxy START.command" << SCRIPT
#!/bin/bash
PROXY_HOST="$PROXY_HOST"
SSH_USER="$SSH_USER"
SQUID_PORT="3128"
SOCKS_PORT="1080"
SSH_KEY="$SSH_KEY"
TARGET_API_HOST="$TARGET_API_HOST"
INTERFACES=("Ethernet" "Wi-Fi")
BYPASS=("localhost" "127.0.0.1" "*.local" "192.168.0.0/16" "10.0.0.0/8" "172.16.0.0/12")

cd "\$(dirname "\$0")"
clear

echo "======================================"
echo "  PROXY START — \$(date '+%H:%M:%S')"
echo "======================================"
echo ""

echo "=== 1. SOCKS5 tunnel (browsers) ==="
pkill -f "ssh -D \$SOCKS_PORT.*\$PROXY_HOST" 2>/dev/null && sleep 1 || true
ssh -D \$SOCKS_PORT -N -f \\
  -o ServerAliveInterval=15 \\
  -o ServerAliveCountMax=3 \\
  -o ExitOnForwardFailure=yes \\
  -o StrictHostKeyChecking=no \\
  -o ConnectTimeout=10 \\
  -i "\$SSH_KEY" \\
  \${SSH_USER}@\${PROXY_HOST}
pgrep -f "ssh -D \$SOCKS_PORT.*\$PROXY_HOST" >/dev/null 2>&1 \\
  && echo "  [OK] localhost:\$SOCKS_PORT" \\
  || echo "  [FAIL] Could not start"
echo ""

echo "=== 2. API tunnel for \$TARGET_API_HOST ==="
sudo pkill -f "ssh -L 443:\${TARGET_API_HOST}" 2>/dev/null && sleep 1 || true
sudo ssh -L 443:\${TARGET_API_HOST}:443 -N -f \\
  -o ServerAliveInterval=15 \\
  -o ServerAliveCountMax=3 \\
  -o ExitOnForwardFailure=yes \\
  -o StrictHostKeyChecking=no \\
  -o ConnectTimeout=10 \\
  -i "\$SSH_KEY" \\
  \${SSH_USER}@\${PROXY_HOST}
pgrep -f "ssh -L 443:\${TARGET_API_HOST}" >/dev/null 2>&1 \\
  && echo "  [OK] localhost:443 -> \${TARGET_API_HOST}:443" \\
  || echo "  [FAIL] Could not start"

if ! grep -q "\$TARGET_API_HOST" /etc/hosts; then
  echo "127.0.0.1 \$TARGET_API_HOST" | sudo tee -a /etc/hosts >/dev/null
  echo "  [OK] Added /etc/hosts entry"
fi
echo ""

echo "=== 3. Browser proxy (SOCKS5) ==="
for iface in "\${INTERFACES[@]}"; do
  networksetup -setwebproxystate "\$iface" off 2>/dev/null
  networksetup -setsecurewebproxystate "\$iface" off 2>/dev/null
  networksetup -setautoproxystate "\$iface" off 2>/dev/null
  networksetup -setsocksfirewallproxy "\$iface" 127.0.0.1 \$SOCKS_PORT 2>/dev/null
  networksetup -setsocksfirewallproxystate "\$iface" on 2>/dev/null
  networksetup -setproxybypassdomains "\$iface" "\${BYPASS[@]}" 2>/dev/null
  echo "  [OK] \$iface: SOCKS enabled"
done
echo ""

echo "=== 4. Verify ==="
echo -n "  SOCKS5: "; curl --socks5-hostname 127.0.0.1:\$SOCKS_PORT -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"; echo ""
echo -n "  Squid:  "; curl -x http://\${PROXY_HOST}:\${SQUID_PORT} -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"; echo ""
echo -n "  API:    "; curl --noproxy '*' -s --max-time 5 -o /dev/null -w "HTTP %{http_code}\\n" https://\${TARGET_API_HOST}/v1/messages -H "x-api-key: test" -H "anthropic-version: 2023-06-01" 2>&1 || echo "FAILED"
echo ""
echo "======================================"
echo "  ALL DONE. Restart your browser."
echo "======================================"
echo ""
read -p "Press Enter to close..."
SCRIPT

# --- Proxy STOP ---
cat > ~/VPN/"Proxy STOP.command" << SCRIPT
#!/bin/bash
PROXY_HOST="$PROXY_HOST"
TARGET_API_HOST="$TARGET_API_HOST"
INTERFACES=("Ethernet" "Wi-Fi")

cd "\$(dirname "\$0")"
clear

echo "======================================"
echo "  PROXY STOP — \$(date '+%H:%M:%S')"
echo "======================================"
echo ""

echo -n "  SOCKS5 tunnel: "
pkill -f "ssh -D 1080.*\$PROXY_HOST" 2>/dev/null && echo "STOPPED" || echo "was not running"

echo -n "  API tunnel:    "
sudo pkill -f "ssh -L 443:\${TARGET_API_HOST}" 2>/dev/null && echo "STOPPED" || echo "was not running"

echo -n "  System proxy:  "
for iface in "\${INTERFACES[@]}"; do
  networksetup -setsocksfirewallproxystate "\$iface" off 2>/dev/null
  networksetup -setwebproxystate "\$iface" off 2>/dev/null
  networksetup -setsecurewebproxystate "\$iface" off 2>/dev/null
  networksetup -setautoproxystate "\$iface" off 2>/dev/null
done
echo "DISABLED"

echo ""
echo "======================================"
echo "  PROXY OFF. Restart your browser."
echo "======================================"
echo ""
read -p "Press Enter to close..."
SCRIPT

# --- Proxy STATUS ---
cat > ~/VPN/"Proxy STATUS.command" << SCRIPT
#!/bin/bash
PROXY_HOST="$PROXY_HOST"
SOCKS_PORT="1080"
SQUID_PORT="3128"
TARGET_API_HOST="$TARGET_API_HOST"

cd "\$(dirname "\$0")"
clear

echo "============================================"
echo "  PROXY STATUS — \$(date '+%H:%M:%S')"
echo "============================================"
echo ""

echo "=== TUNNELS ==="
pgrep -f "ssh -D \$SOCKS_PORT.*\$PROXY_HOST" >/dev/null 2>&1 \\
  && echo "  SOCKS5: [RUNNING]" \\
  || echo "  SOCKS5: [STOPPED]"
pgrep -f "ssh -L 443:\$TARGET_API_HOST" >/dev/null 2>&1 \\
  && echo "  API:    [RUNNING]" \\
  || echo "  API:    [STOPPED]"
echo ""

echo "=== SYSTEM PROXY ==="
for iface in "Ethernet" "Wi-Fi"; do
  enabled=\$(networksetup -getsocksfirewallproxy "\$iface" 2>/dev/null | grep "^Enabled" | awk '{print \$2}')
  echo "  \$iface SOCKS: \$enabled"
done
echo ""

echo "=== /etc/hosts ==="
entry=\$(grep "\$TARGET_API_HOST" /etc/hosts 2>/dev/null)
[ -n "\$entry" ] && echo "  \$entry" || echo "  NO ENTRY for \$TARGET_API_HOST"
echo ""

echo "=== CONNECTIVITY ==="
echo -n "  Direct: "; curl --noproxy '*' -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"; echo ""
echo -n "  SOCKS5: "; curl --socks5-hostname 127.0.0.1:\$SOCKS_PORT -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"; echo ""
echo -n "  Squid:  "; curl -x http://\$PROXY_HOST:\$SQUID_PORT -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "FAILED"; echo ""
echo -n "  API:    "; curl --noproxy '*' -s --max-time 5 -o /dev/null -w "HTTP %{http_code}\\n" https://\$TARGET_API_HOST/v1/messages -H "x-api-key: test" -H "anthropic-version: 2023-06-01" 2>&1 || echo "FAILED"
echo ""

echo "============================================"
echo ""
read -p "Press Enter to close..."
SCRIPT

chmod +x ~/VPN/"Proxy START.command" ~/VPN/"Proxy STOP.command" ~/VPN/"Proxy STATUS.command"
echo "  Generated: ~/VPN/Proxy START.command"
echo "  Generated: ~/VPN/Proxy STOP.command"
echo "  Generated: ~/VPN/Proxy STATUS.command"
echo ""

# --- 4. Desktop shortcuts (symlinks) ---
echo "=== 4. Creating Desktop shortcuts ==="
ln -sf ~/VPN/"Proxy START.command" ~/Desktop/"Proxy START.command"
ln -sf ~/VPN/"Proxy STOP.command"  ~/Desktop/"Proxy STOP.command"
ln -sf ~/VPN/"Proxy STATUS.command" ~/Desktop/"Proxy STATUS.command"
echo "  Proxy START → Desktop"
echo "  Proxy STOP  → Desktop"
echo "  Proxy STATUS → Desktop"
echo ""

# --- 5. Shell aliases ---
echo "=== 5. Adding shell helpers to ~/.zshrc ==="

# Remove old proxy block if present
sed -i '' '/# === Proxy configuration ===/,/^# === End proxy ===/d' ~/.zshrc 2>/dev/null || true

cat >> ~/.zshrc << ZSHRC

# === Proxy configuration ===
export HTTP_PROXY="http://${PROXY_HOST}:3128"
export HTTPS_PROXY="http://${PROXY_HOST}:3128"
export http_proxy="http://${PROXY_HOST}:3128"
export https_proxy="http://${PROXY_HOST}:3128"
export NO_PROXY="localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,${TARGET_API_HOST}"
export no_proxy="localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,${TARGET_API_HOST}"

tunnel-start() { bash ~/VPN/socks-tunnel.sh; }
tunnel-stop()  { pkill -f "ssh -D 1080.*${PROXY_HOST}" 2>/dev/null && echo "Tunnel stopped." || echo "No tunnel running."; }
proxy-off()    { unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy; echo "Proxy OFF"; }
proxy-on()     {
  export HTTP_PROXY="http://${PROXY_HOST}:3128"
  export HTTPS_PROXY="http://${PROXY_HOST}:3128"
  export http_proxy="http://${PROXY_HOST}:3128"
  export https_proxy="http://${PROXY_HOST}:3128"
  echo "Proxy ON"
}
proxy-status() {
  echo "=== Terminal (Squid) ==="
  [ -n "\$HTTP_PROXY" ] && echo "  ON: \$HTTP_PROXY" || echo "  OFF"
  echo ""
  echo "=== SOCKS5 tunnel (browsers) ==="
  pgrep -f "ssh -D 1080.*${PROXY_HOST}" >/dev/null 2>&1 && echo "  RUNNING" || echo "  NOT RUNNING"
  echo ""
  echo "=== API tunnel ==="
  pgrep -f "ssh -L 443:${TARGET_API_HOST}" >/dev/null 2>&1 && echo "  RUNNING" || echo "  NOT RUNNING"
}
proxy-fix() { bash ~/VPN/"Proxy START.command"; }
# === End proxy ===
ZSHRC
echo "  Added proxy env vars and helper functions"
echo ""

# --- 6. LaunchAgent for SOCKS5 auto-start ---
echo "=== 6. Auto-start (LaunchAgent) ==="
mkdir -p ~/Library/LaunchAgents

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
        <string>${SSH_KEY}</string>
        <string>${SSH_USER}@${PROXY_HOST}</string>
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
echo "  SOCKS5 tunnel: auto-starts on login"

# --- 7. LaunchDaemon for API tunnel auto-start ---
echo ""
echo "=== 7. Auto-start (LaunchDaemon — requires sudo) ==="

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
        <string>443:${TARGET_API_HOST}:443</string>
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
        <string>${SSH_KEY}</string>
        <string>${SSH_USER}@${PROXY_HOST}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardErrorPath</key>
    <string>$HOME/VPN/api-tunnel.log</string>
    <key>StandardOutPath</key>
    <string>$HOME/VPN/api-tunnel.log</string>
</dict>
</plist>
PLIST

sudo launchctl unload /Library/LaunchDaemons/com.proxy.api-tunnel.plist 2>/dev/null || true
sudo launchctl load /Library/LaunchDaemons/com.proxy.api-tunnel.plist
echo "  API tunnel: auto-starts on boot"
echo ""

# --- Done ---
echo "============================================"
echo "  INSTALLATION COMPLETE"
echo ""
echo "  Desktop shortcuts created:"
echo "    Proxy START  — start all tunnels"
echo "    Proxy STOP   — stop everything"
echo "    Proxy STATUS — check health"
echo ""
echo "  Terminal commands:"
echo "    proxy-on / proxy-off / proxy-status"
echo "    tunnel-start / tunnel-stop"
echo "    proxy-fix"
echo ""
echo "  Auto-start: tunnels restart on reboot"
echo ""
echo "  Run 'source ~/.zshrc' or open a new terminal."
echo "============================================"
