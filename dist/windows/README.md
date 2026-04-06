# Proxy Setup — Windows

## Prerequisites

- Windows 10 (1809+) or Windows 11
- OpenSSH client (built-in, check with: `ssh -V` in PowerShell)

## Quick Start

1. Right-click `install.bat` → **Run as administrator**
2. Follow the prompts (enter server IP, SSH user, etc.)
3. Double-click **Proxy START** on your Desktop

## What's Inside

| File | Purpose |
|------|---------|
| `install.bat` | One-time setup: generates SSH key, creates scripts, adds Desktop shortcuts |
| `Proxy START.bat` | Double-click to start all proxy tunnels (auto-elevates to Admin) |
| `Proxy STOP.bat` | Double-click to stop everything |
| `Proxy STATUS.bat` | Double-click to check health |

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
