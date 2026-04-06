# Proxy Toolkit (macOS + Windows)

Reusable proxy setup toolkit for deploying a Linux Squid proxy server and managing client proxy launch/stop flows on macOS and Windows.

This repo is designed to be configuration-driven via `.env.local`.

## Highlights

- Server bootstrap for Squid (`scripts/templates/server/setup-squid.sh`)
- macOS launcher scripts (`launchers/macos`)
- Windows launcher scripts (`launchers/windows`)
- Diagnostics and speed tests (`scripts/diagnose.sh`, `scripts/proxy-speedtest.sh`)
- Admin handoff guide (`ADMIN_PROXY_SETUP_MAC_WINDOWS.md`)

## Quick Start

1. Copy env template:

```bash
cp .env.example .env.local
```

2. Fill `.env.local` with your real values (host, user, ports, ACLs, etc.).
3. Use scripts:
   - macOS full setup: `bash scripts/setup-proxy.sh`
   - macOS SOCKS only: `bash scripts/socks-tunnel.sh`
   - Windows launcher: run `launchers/windows/Proxy START.bat` as Administrator

## Services Configuration

Edit `services.json` to choose which services route through the proxy:

```json
{
  "anthropic": { "enabled": true,  "domains": ["anthropic.com", "claude.ai"] },
  "openai":    { "enabled": true,  "domains": ["openai.com", "chatgpt.com", ...] },
  "discord":   { "enabled": true,  "domains": ["discord.com", "discord.gg", ...] },
  "npm":       { "enabled": false, "domains": ["npmjs.org", "registry.npmjs.org"] }
}
```

After editing, regenerate the PAC files:

```bash
bash scripts/generate-pac.sh
```

## Project Layout

- `services.json` - which services/domains route through the proxy
- `scripts/` - operational scripts (env-driven)
- `scripts/templates/` - clean templates for new server/client setup
- `launchers/` - one-click launchers for macOS/Windows
- `dist/` - distribution-oriented installer packages
- `ADMIN_PROXY_SETUP_MAC_WINDOWS.md` - admin-facing setup doc
- `.env.example` - required config keys

## Public Repo Safety

Before publishing publicly:

- Keep `.env.local` private (already gitignored). Create yours from `.env.example`.
- Do not publish private VPN configs or any real credentials.
- All documentation uses placeholder values (`<PROXY_SERVER_IP>`, `<SSH_PASSWORD>`, `<CLIENT_IP_*>`).

## Verification

Shell syntax checks:

```bash
bash -n scripts/*.sh launchers/macos/*.command
```

Basic runtime checks:

```bash
bash scripts/diagnose.sh
bash scripts/proxy-speedtest.sh
```

## License

Add your preferred license before publishing (MIT/Apache-2.0/etc).
