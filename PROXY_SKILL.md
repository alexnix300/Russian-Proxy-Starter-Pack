# Proxy Management — macOS

Three proxy paths through a proxy server (<PROXY_SERVER_IP>) to bypass ISP restrictions.

## Architecture

```
Browsers    → SOCKS5 tunnel (localhost:1080) ──SSH──→ Proxy Server ──→ Internet
Claude Code → direct SSH tunnel (localhost:443) ────→ Proxy Server ──→ api.anthropic.com
Terminal    → Squid HTTP proxy (<PROXY_SERVER_IP>:3128) ───────────→ Internet
```

- **Browsers**: SOCKS5 tunnel — fast, no per-connection overhead
- **Claude Code**: direct SSH port forward to api.anthropic.com:443 — bypasses Squid (which breaks streaming on second message)
- **Terminal tools** (curl, npm, git): Squid HTTP proxy via env vars

## Fix Everything

```bash
bash ~/VPN/setup-proxy.sh
```

Requires sudo (port 443 + /etc/hosts). Restart browser after.

## Commands

| Command | What it does |
|---|---|
| `proxy-fix` | Run full setup script |
| `proxy-status` | Show all tunnel/proxy states |
| `tunnel-start` | Restart SOCKS5 tunnel |
| `tunnel-stop` | Stop SOCKS5 tunnel |
| `proxy-on` | Enable Squid env vars |
| `proxy-off` | Disable Squid env vars |

## Key Details

### Why three paths?

| Path | Why not use for everything? |
|---|---|
| SOCKS5 tunnel | Node.js (Claude Code) ignores ALL_PROXY with SOCKS5 |
| Squid HTTP proxy | Breaks streaming APIs on second message (connection reuse bug) |
| Direct SSH tunnel | Only forwards one domain (api.anthropic.com) |

### /etc/hosts override

`/etc/hosts` has `127.0.0.1 api.anthropic.com` so Claude Code connects to localhost:443 instead of the real blocked IP. The SSH tunnel forwards this to the real server via Proxy Server.

`api.anthropic.com` is in `NO_PROXY` so terminal tools don't send it through Squid — it goes through the direct tunnel instead.

### Auto-start

`~/Library/LaunchAgents/com.proxy.socks-tunnel.plist` auto-starts the SOCKS5 tunnel on login (KeepAlive: true).

The Anthropic direct tunnel needs sudo (port 443), so it must be started manually via `bash ~/VPN/setup-proxy.sh` after reboot.

## Troubleshooting

### Claude Code hangs / doesn't respond

```bash
# Check tunnel is running
pgrep -f "ssh -L 443:api.anthropic.com"

# If not running
bash ~/VPN/setup-proxy.sh

# Verify /etc/hosts
grep anthropic /etc/hosts
# Must show: 127.0.0.1 api.anthropic.com

# Verify api.anthropic.com is in NO_PROXY
echo $NO_PROXY
```

### Browser shows your local IP

```bash
proxy-status
# If SOCKS5 tunnel NOT RUNNING:
tunnel-start
# Then restart browser
```

### Terminal tools can't reach blocked sites

```bash
echo $HTTP_PROXY
# If empty: source ~/.zshrc or open new terminal

# Test Squid
curl -x http://<PROXY_SERVER_IP>:3128 -s https://ifconfig.me
```

### After reboot

```bash
bash ~/VPN/setup-proxy.sh
# Restart browser
```

SOCKS5 tunnel auto-starts via launchd. Anthropic tunnel needs manual start (sudo).

## Server Admin

```bash
ssh root@<PROXY_SERVER_IP>

systemctl status squid
tail -50 /var/log/squid/access.log
squid -k reconfigure
```

### Whitelisted IPs

| Machine | IP |
|---|---|
| Client 1 | `<CLIENT_IP_1>` |
| Client 2 | `<CLIENT_IP_2>` |
| Client 3 | `<CLIENT_IP_3>` |

## Key Files

| File | Purpose |
|---|---|
| `~/.zshrc` | Proxy env vars + commands |
| `~/VPN/setup-proxy.sh` | Master setup (all three paths) |
| `~/VPN/socks-tunnel.sh` | SOCKS5 tunnel only |
| `~/VPN/diagnose.sh` | Full diagnostic |
| `~/VPN/tunnel.log` | SSH tunnel log |
| `/etc/hosts` | api.anthropic.com → 127.0.0.1 |
| `~/Library/LaunchAgents/com.proxy.socks-tunnel.plist` | Auto-start SOCKS5 |
| `~/.ssh/id_ed25519` | SSH key (passwordless) |
