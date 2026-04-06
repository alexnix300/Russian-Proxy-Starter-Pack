# Proxy Distribution Package

Self-contained setup packages for a 3-path SSH proxy system.

## Structure

```
dist/
  SERVER_SETUP.md      ← Run this on the Linux proxy server first
  macos/
    install.sh         ← Run on macOS client (interactive, asks for config)
    proxy.pac          ← Optional PAC file for selective browser proxying
    README.md
  windows/
    install.bat        ← Run on Windows client as Admin (interactive, asks for config)
    README.md
```

## Setup Order

1. **Server** — Follow `SERVER_SETUP.md` to install Squid + configure SSH on the Linux server
2. **Client** — Give the admin the `macos/` or `windows/` folder depending on the client OS
3. **Run installer** — `bash install.sh` (macOS) or right-click `install.bat` → Run as Admin (Windows)
4. **Done** — Desktop shortcuts are created: Start, Stop, Status

## What the Installer Does

- Generates SSH key (if needed) and copies it to the server
- Creates `~/VPN/` with Start/Stop/Status scripts
- Places shortcuts on the Desktop
- Configures auto-start on boot (launchd on macOS, Task Scheduler on Windows)
- Sets up terminal proxy environment variables
- macOS: adds helper commands to `~/.zshrc` (`proxy-on`, `proxy-off`, `proxy-status`, etc.)

## Architecture

```
Browsers    → SOCKS5 tunnel (localhost:1080)       ──SSH──→  Proxy Server  ──→  Internet
Claude Code → SSH port forward (localhost:443)      ──SSH──→  Proxy Server  ──→  API
Terminal    → Squid HTTP proxy (server:3128)         ─────────────────────────→  Internet
```

No credentials or server IPs are stored in these files — the installer asks for them interactively.
