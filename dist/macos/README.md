# Proxy Setup — macOS

## Quick Start

1. Open Terminal, `cd` to this folder
2. Run `bash install.sh` (sets permissions + asks for config)
3. Double-click **Proxy START** on your Desktop

## What's Inside

| File | Purpose |
|------|---------|
| `install.sh` | One-time setup: creates scripts, sets permissions, creates Desktop shortcuts |
| `Proxy START.command` | Double-click to start all proxy tunnels |
| `Proxy STOP.command` | Double-click to stop everything |
| `Proxy STATUS.command` | Double-click to check health |
| `proxy.pac` | Optional PAC file for selective browser proxying |

## Architecture

```
Browsers    → SOCKS5 tunnel (localhost:1080)       ──SSH──→  Proxy Server  ──→  Internet
Claude Code → SSH port forward (localhost:443)      ──SSH──→  Proxy Server  ──→  api.anthropic.com
Terminal    → Squid HTTP proxy (server:3128)         ─────────────────────────→  Internet
```

## After Install

| Action | How |
|--------|-----|
| Start proxy | Double-click **Proxy START** on Desktop |
| Stop proxy | Double-click **Proxy STOP** on Desktop |
| Check status | Double-click **Proxy STATUS** on Desktop |
| Terminal shortcuts | `proxy-on`, `proxy-off`, `proxy-status`, `tunnel-start`, `tunnel-stop`, `proxy-fix` |
