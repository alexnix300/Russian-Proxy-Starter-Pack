# Proxy Server Setup (Admin Handoff)

This document is a clean, reusable guide to deploy a **new proxy server** and provide **simple ON/OFF scripts** for macOS and Windows clients.

No real credentials, IPs, or server-identifying data are included.

## 0) Repo Configuration via Env

This repo is now env-driven:

- `.env.example` - template for all required values
- `.env.local` - local real values (ignored by git)

Populate `.env.local` first (copy from `.env.example`) and keep it private.

## 1) Proxy Types Used

- `HTTP/HTTPS proxy (Squid)`  
  - Best for terminal/dev tools (`curl`, `git`, `npm`, package managers)
  - Runs on server port `3128` by default
- `SOCKS5 over SSH` (optional)  
  - Good for browser routing and apps that support SOCKS directly
  - Typical local port `1080`
- `PAC selective proxy` (optional)  
  - Browser/domain-level split routing (proxy only blocked domains)

For a stable baseline, deploy Squid first, then optionally add SOCKS5/PAC.

## 2) What To Send To Admin

Provide these files:

- `scripts/templates/server/setup-squid.sh`
- `scripts/templates/mac/proxy-on.sh`
- `scripts/templates/mac/proxy-off.sh`
- `scripts/templates/windows/proxy-on.ps1`
- `scripts/templates/windows/proxy-off.ps1`
- `.env.example`

## 3) Server Bootstrap (Ubuntu)

1. Copy `setup-squid.sh` to the new server.
2. Edit only placeholder values:
   - `ALLOWED_CLIENTS` (trusted public IPs/CIDRs)
   - `SQUID_PORT` (default `3128`)
3. Run:

```bash
sudo bash setup-squid.sh
```

4. Verify from server:

```bash
curl -x http://127.0.0.1:3128 https://httpbin.org/ip
sudo systemctl status squid --no-pager
```

## 4) Client Setup - macOS

### Turn Proxy ON

```bash
bash proxy-on.sh PROXY_SERVER_IP 3128
```

What it does:
- Applies system HTTP/HTTPS proxy on active network services
- Writes shell env helper to `~/.proxy-env`

Then apply env in terminal:

```bash
source ~/.proxy-env
```

### Turn Proxy OFF

```bash
bash proxy-off.sh
```

What it does:
- Disables system HTTP/HTTPS proxy on active services
- Removes `~/.proxy-env` and unsets env vars in current shell

## 5) Client Setup - Windows

Open PowerShell **as current user**.

### Turn Proxy ON

```powershell
.\proxy-on.ps1 -ProxyHost "PROXY_SERVER_IP" -ProxyPort 3128
```

What it does:
- Enables Windows WinINET proxy (`Internet Options` + most GUI apps)
- Sets user env vars: `HTTP_PROXY`, `HTTPS_PROXY`, `NO_PROXY`
- Imports proxy into WinHTTP

### Turn Proxy OFF

```powershell
.\proxy-off.ps1
```

What it does:
- Disables WinINET proxy
- Clears user proxy env vars
- Resets WinHTTP proxy

## 6) Validation Checklist

- Server:
  - `squid` service is active
  - Firewall allows `SQUID_PORT/tcp`
  - Only trusted client IPs/CIDRs are allowed
- macOS:
  - `networksetup -getwebproxy "<service>"` shows `Enabled: Yes` when ON
  - `curl https://httpbin.org/ip` returns proxy egress IP after `source ~/.proxy-env`
- Windows:
  - `netsh winhttp show proxy` displays configured proxy when ON
  - `Invoke-WebRequest https://httpbin.org/ip` succeeds through proxy

## 7) Security Notes (Important)

- Never whitelist `0.0.0.0/0`.
- Prefer fixed trusted IPs or strict CIDR ranges.
- Rotate SSH keys/passwords per policy; do not store secrets in scripts.
- Keep server patched (`apt update && apt upgrade`), and monitor `/var/log/squid/access.log`.
