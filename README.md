# Russian Proxy Starter Pack

Turnkey proxy toolkit for bypassing Russian ISP restrictions. Deploy a Squid proxy on any overseas Linux server, then connect macOS or Windows clients with one command.

Three proxy paths — each solving a specific limitation:

```
Browsers    → SOCKS5 tunnel (localhost:1080)  ──SSH──→ Proxy Server ──→ Internet
Claude Code → SSH port forward (localhost:443) ──SSH──→ Proxy Server ──→ api.anthropic.com
Terminal    → Squid HTTP proxy ──────────────────────→ Proxy Server ──→ Internet
```

## Quick Start

```bash
# 1. Clone
git clone https://github.com/alexnix300/proxy.git && cd proxy

# 2. Configure
cp .env.example .env.local
# Edit .env.local — set your server IP, SSH credentials, allowed client IPs

# 3. Deploy server (run on your Linux VPS)
bash scripts/templates/server/setup-squid.sh

# 4. Connect (macOS)
bash scripts/setup-proxy.sh

# 5. Connect (Windows — run as Administrator)
launchers\windows\Proxy START.bat
```

## Choose What to Proxy

Edit `services.json` to toggle which services route through the proxy:

```json
{
  "anthropic": { "enabled": true,  "domains": ["anthropic.com", "claude.ai"] },
  "openai":    { "enabled": true,  "domains": ["openai.com", "chatgpt.com"] },
  "discord":   { "enabled": true,  "domains": ["discord.com", "discord.gg"] },
  "npm":       { "enabled": false, "domains": ["npmjs.org", "registry.npmjs.org"] }
}
```

Then regenerate PAC files:

```bash
bash scripts/generate-pac.sh
```

## Why Three Paths?

| Path | Best for | Limitation |
|---|---|---|
| SOCKS5 tunnel | Browsers | Node.js ignores SOCKS5 via `ALL_PROXY` |
| Squid HTTP proxy | Terminal tools (curl, npm, git) | Breaks streaming APIs on second request |
| Direct SSH tunnel | Claude Code / streaming APIs | Only forwards one domain |

## Project Layout

```
.env.example                  # Config template — copy to .env.local
services.json                 # Toggle proxied services/domains
scripts/
  setup-proxy.sh              # Full macOS setup (all 3 paths)
  socks-tunnel.sh             # SOCKS5 tunnel only
  diagnose.sh                 # Full proxy diagnostic
  generate-pac.sh             # Generate PAC files from services.json
  proxy-speedtest.sh          # Speed comparison: direct vs proxy
  templates/server/            # Server bootstrap scripts
launchers/
  macos/                      # One-click .command files
  windows/                    # One-click .bat/.ps1 files
dist/
  macos/                      # Self-contained macOS installer
  windows/                    # Self-contained Windows installer
```

## Documentation

| File | Description |
|---|---|
| `ADMIN_SETUP_GUIDE.md` | Full 3-path setup guide (admin reference) |
| `PROXY_SETUP_GUIDE.md` | Step-by-step macOS setup |
| `PROXY_SETUP_GUIDE_RU.md` | Пошаговая настройка (на русском) |
| `PROXY_SKILL.md` | Quick reference — commands & troubleshooting |
| `quick-proxy-setup.md` | Minimal setup cheatsheet |
| `overview.md` | Architecture overview |

## Verification

```bash
# Syntax check all scripts
bash -n scripts/*.sh launchers/macos/*.command

# Run diagnostics
bash scripts/diagnose.sh
bash scripts/proxy-speedtest.sh
```

## Security

- `.env.local` is gitignored — never committed
- All docs use placeholders (`<PROXY_SERVER_IP>`, `<SSH_PASSWORD>`, `<CLIENT_IP_*>`)
- No real credentials in this repo

## License

MIT
