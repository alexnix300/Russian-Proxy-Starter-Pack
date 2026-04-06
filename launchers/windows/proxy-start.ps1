$ErrorActionPreference = "Stop"

$envFile = Join-Path (Join-Path $PSScriptRoot "..\..") ".env.local"
if (-not (Test-Path $envFile)) {
  Write-Host "Missing $envFile. Copy .env.example to .env.local and fill values." -ForegroundColor Red
  exit 1
}

$cfg = @{}
Get-Content $envFile | ForEach-Object {
  if ($_ -match "^\s*#" -or $_ -match "^\s*$") { return }
  if ($_ -match "^\s*([A-Za-z_][A-Za-z0-9_]*)=(.*)$") {
    $k = $matches[1]
    $v = $matches[2].Trim()
    if (($v.StartsWith("'") -and $v.EndsWith("'")) -or ($v.StartsWith('"') -and $v.EndsWith('"'))) {
      $v = $v.Substring(1, $v.Length - 2)
    }
    $cfg[$k] = $v
  }
}

$PROXY_HOST = $cfg["PROXY_HOST"]
if (-not $PROXY_HOST) { throw "PROXY_HOST is missing in .env.local" }
$SSH_USER = if ($cfg["SSH_USER"]) { $cfg["SSH_USER"] } else { "root" }
$SQUID_PORT = if ($cfg["SQUID_PORT"]) { $cfg["SQUID_PORT"] } else { "3128" }
$SOCKS_PORT = if ($cfg["SOCKS_PORT"]) { $cfg["SOCKS_PORT"] } else { "1080" }
$TARGET_API_HOST = if ($cfg["TARGET_API_HOST"]) { $cfg["TARGET_API_HOST"] } else { "api.anthropic.com" }
$SSH_KEY = if ($cfg["SSH_KEY_PATH_WINDOWS"]) { $cfg["SSH_KEY_PATH_WINDOWS"] } else { "$env:USERPROFILE\.ssh\id_ed25519" }

Write-Host "======================================" -ForegroundColor Cyan
Write-Host "  PROXY START" -ForegroundColor Cyan
Write-Host "======================================" -ForegroundColor Cyan
Write-Host ""

Get-Process ssh -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep 1

Write-Host "=== 1. SOCKS5 tunnel (browsers) ===" -ForegroundColor Yellow
Start-Process -NoNewWindow ssh -ArgumentList @(
  "-D", $SOCKS_PORT, "-N",
  "-o", "ServerAliveInterval=15",
  "-o", "ServerAliveCountMax=3",
  "-o", "ExitOnForwardFailure=yes",
  "-o", "StrictHostKeyChecking=no",
  "-o", "ConnectTimeout=10",
  "-i", $SSH_KEY,
  "$SSH_USER@$PROXY_HOST"
)
Start-Sleep 2
Write-Host "  [OK] localhost:$SOCKS_PORT"
Write-Host ""

Write-Host "=== 2. Direct tunnel for $TARGET_API_HOST ===" -ForegroundColor Yellow
Start-Process -NoNewWindow ssh -ArgumentList @(
  "-L", "443:${TARGET_API_HOST}:443", "-N",
  "-o", "ServerAliveInterval=15",
  "-o", "ServerAliveCountMax=3",
  "-o", "ExitOnForwardFailure=yes",
  "-o", "StrictHostKeyChecking=no",
  "-o", "ConnectTimeout=10",
  "-i", $SSH_KEY,
  "$SSH_USER@$PROXY_HOST"
)
Start-Sleep 2
Write-Host "  [OK] localhost:443 -> ${TARGET_API_HOST}:443"
Write-Host ""

$hostsFile = "$env:SystemRoot\System32\drivers\etc\hosts"
$hostsContent = Get-Content $hostsFile -ErrorAction SilentlyContinue
if ($hostsContent -notmatch [regex]::Escape($TARGET_API_HOST)) {
  Add-Content $hostsFile "127.0.0.1 $TARGET_API_HOST"
  Write-Host "  [OK] Added hosts entry"
}

Write-Host "=== 3. System proxy (SOCKS5) ===" -ForegroundColor Yellow
$regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
Set-ItemProperty $regPath ProxyEnable 1
Set-ItemProperty $regPath ProxyServer "socks=127.0.0.1:$SOCKS_PORT"
Set-ItemProperty $regPath ProxyOverride "localhost;127.0.0.1;*.local;192.168.*;10.*"
Write-Host "  [OK] System SOCKS proxy enabled"
Write-Host ""

Write-Host "=== 4. Terminal proxy env vars ===" -ForegroundColor Yellow
$noProxy = if ($cfg["NO_PROXY_LIST"]) { $cfg["NO_PROXY_LIST"] } else { "localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,$TARGET_API_HOST" }
[Environment]::SetEnvironmentVariable("HTTP_PROXY", "http://${PROXY_HOST}:${SQUID_PORT}", "User")
[Environment]::SetEnvironmentVariable("HTTPS_PROXY", "http://${PROXY_HOST}:${SQUID_PORT}", "User")
[Environment]::SetEnvironmentVariable("NO_PROXY", $noProxy, "User")
Write-Host "  [OK] Environment variables set"
Write-Host ""

Write-Host "======================================" -ForegroundColor Cyan
Write-Host "  ALL DONE. Restart your browser." -ForegroundColor Green
Write-Host "======================================" -ForegroundColor Cyan
