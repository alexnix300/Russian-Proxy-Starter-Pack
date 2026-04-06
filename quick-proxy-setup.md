# Quick Proxy Setup — macOS

**Proxy server:** `<PROXY_SERVER_IP>:3128` (Squid HTTP)
**SSH password:** `<SSH_PASSWORD>`

---

## Terminal (permanent)

Add to `~/.zshrc`:

```bash
cat >> ~/.zshrc << 'EOF'

# Remote proxy
export http_proxy=http://<PROXY_SERVER_IP>:3128
export https_proxy=http://<PROXY_SERVER_IP>:3128
export HTTP_PROXY=http://<PROXY_SERVER_IP>:3128
export HTTPS_PROXY=http://<PROXY_SERVER_IP>:3128
EOF
```

Reload:

```bash
source ~/.zshrc
```

---

## System-wide (browsers + GUI apps)

```bash
sudo networksetup -setwebproxy "Ethernet" <PROXY_SERVER_IP> 3128
sudo networksetup -setsecurewebproxy "Ethernet" <PROXY_SERVER_IP> 3128
sudo networksetup -setwebproxystate "Ethernet" on
sudo networksetup -setsecurewebproxystate "Ethernet" on
```

Disable system proxy:

```bash
sudo networksetup -setwebproxystate "Ethernet" off
sudo networksetup -setsecurewebproxystate "Ethernet" off
```

---

## Test

```bash
# Should return <PROXY_SERVER_IP>
curl -s https://ifconfig.me

# Test explicitly via proxy
curl -x http://<PROXY_SERVER_IP>:3128 -s https://ifconfig.me

# Check your real IP (bypass proxy)
curl --noproxy '*' -s https://ifconfig.me
```

---

## Disable proxy for current session

```bash
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY
```

---

## Add a new IP to the proxy whitelist

The proxy uses IP-based access control. If connecting from a new machine/network, SSH into the proxy server and whitelist the new IP.

```bash
# 1. Get the new machine's public IP
curl --noproxy '*' -s https://ifconfig.me

# 2. SSH into the proxy server
ssh root@<PROXY_SERVER_IP>

# 3. Add the new IP to the ACL
sed -i 's/acl allowed_clients src .*/& <NEW_IP>/' /etc/squid/squid.conf
squid -k reconfigure

# 4. Verify
grep 'allowed_clients' /etc/squid/squid.conf
```

---

## Current whitelisted IPs

| Machine | IP |
|---|---|
| Client 1 | `<CLIENT_IP_1>` |
| Client 2 | `<CLIENT_IP_2>` |
| Client 3 | `<CLIENT_IP_3>` |
