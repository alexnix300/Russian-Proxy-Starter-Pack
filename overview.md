# Proxy Service

Three proxy paths through a remote server to bypass ISP restrictions.

## Architecture

```
Browsers    → SOCKS5 tunnel (localhost:1080)  ──SSH──→ Proxy Server ──→ Internet
Claude Code → SSH port forward (localhost:443) ──SSH──→ Proxy Server ──→ api.anthropic.com
Terminal    → Squid HTTP proxy (<PROXY_SERVER_IP>:3128) ───────────→ Internet
```

**Why three paths?**

| Path | Limitation |
|---|---|
| SOCKS5 tunnel | Node.js ignores `ALL_PROXY` with SOCKS5 |
| Squid HTTP proxy | Breaks streaming APIs on second message (connection reuse bug) |
| Direct SSH tunnel | Only forwards one domain (`api.anthropic.com`) |

## Quick Commands

| Command | What it does |
|---|---|
| `bash ~/VPN/setup-proxy.sh` | Full setup (all 3 paths, requires sudo) |
| `proxy-status` | Show all tunnel/proxy states |
| `proxy-fix` | Alias for setup-proxy.sh |
| `tunnel-start` / `tunnel-stop` | SOCKS5 tunnel control |
| `proxy-on` / `proxy-off` | Toggle Squid env vars |

## Ports & IPs

| Component | Address |
|---|---|
| SOCKS5 tunnel | `localhost:1080` |
| Anthropic tunnel | `localhost:443` → `api.anthropic.com:443` |
| Squid proxy | `<PROXY_SERVER_IP>:3128` |
| Proxy server | `<PROXY_SERVER_IP>` (SSH as root) |

## Auto-Start

| Service | Mechanism | Requires Manual Start? |
|---|---|---|
| SOCKS5 tunnel | LaunchAgent (`com.proxy.socks-tunnel.plist`) | No — auto on login |
| Anthropic tunnel | LaunchDaemon (`com.proxy.anthropic-tunnel.plist`) | No — auto on boot |

## DNS Override

`/etc/hosts` contains `127.0.0.1 api.anthropic.com` so Claude Code hits the local SSH tunnel instead of the blocked real IP. `api.anthropic.com` is in `NO_PROXY` to bypass Squid.

## Documentation (this directory)

| File | Description |
|---|---|
| `PROXY_SKILL.md` | Concise proxy reference (commands, troubleshooting) |
| `PROXY_SETUP_GUIDE.md` | Full setup guide (step-by-step) |
| `PROXY_SETUP_GUIDE_RU.md` | Squid-only setup guide (Russian) |
| `quick-proxy-setup.md` | Quick proxy reference |
| `proxy.pac` | PAC file for selective browser proxying |
| `services.json` | Configurable service/domain groups for PAC |

## Scripts (in `scripts/` subdirectory)

| Script | Description |
|---|---|
| `setup-proxy.sh` | Master setup — all three proxy paths (requires sudo) |
| `socks-tunnel.sh` | SOCKS5 tunnel only |
| `diagnose.sh` | Full proxy diagnostic |
| `install-autostart.sh` | Install LaunchAgent/LaunchDaemon for auto-start |
| `fix-squid.sh` | Rollback/fix Squid config on proxy server |
| `optimize-squid.sh` | Apply optimized Squid config on proxy server |
| `generate-pac.sh` | Generate PAC files from `services.json` |
| `check-network.sh` | List network services and proxy settings |
| `proxy-speedtest.sh` | Speed comparison: direct vs proxy |
| `setup-selective-proxy.sh` | PAC-based selective proxying |
| `setup-socks-proxy.sh` | Set up SOCKS5 as system proxy |
| `test-streaming.sh` | Test streaming API through different proxy paths |

> **Note:** `~/VPN/setup-proxy.sh`, `~/VPN/socks-tunnel.sh`, and `~/VPN/diagnose.sh` are symlinks pointing here. Log files (`tunnel.log`, `anthropic-tunnel.log`) remain in `~/VPN/`.
