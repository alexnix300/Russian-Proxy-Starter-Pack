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
$SQUID_PORT = if ($cfg["SQUID_PORT"]) { $cfg["SQUID_PORT"] } else { "3128" }
$TARGET_API_HOST = if ($cfg["TARGET_API_HOST"]) { $cfg["TARGET_API_HOST"] } else { "api.anthropic.com" }

Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  PROXY STATUS" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "=== TUNNELS ===" -ForegroundColor Yellow
$sshs = Get-Process ssh -ErrorAction SilentlyContinue
if ($sshs) {
  Write-Host "  SSH processes: $($sshs.Count) running" -ForegroundColor Green
  $sshs | ForEach-Object { Write-Host "    PID $($_.Id)" }
} else {
  Write-Host "  SSH processes: NONE" -ForegroundColor Red
}
Write-Host ""

Write-Host "=== SYSTEM PROXY ===" -ForegroundColor Yellow
$rp = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
$en = (Get-ItemProperty $rp).ProxyEnable
$sv = (Get-ItemProperty $rp).ProxyServer
Write-Host "  Enabled: $(if ($en) { 'YES' } else { 'NO' })"
Write-Host "  Server:  $sv"
Write-Host ""

Write-Host "=== ENVIRONMENT ===" -ForegroundColor Yellow
Write-Host "  HTTP_PROXY:  $([Environment]::GetEnvironmentVariable('HTTP_PROXY', 'User'))"
Write-Host "  HTTPS_PROXY: $([Environment]::GetEnvironmentVariable('HTTPS_PROXY', 'User'))"
Write-Host "  NO_PROXY:    $([Environment]::GetEnvironmentVariable('NO_PROXY', 'User'))"
Write-Host ""

Write-Host "=== HOSTS FILE ===" -ForegroundColor Yellow
$he = Select-String "$env:SystemRoot\System32\drivers\etc\hosts" -Pattern $TARGET_API_HOST -ErrorAction SilentlyContinue
Write-Host "  $(if ($he) { $he.Line } else { 'NO ENTRY for ' + $TARGET_API_HOST })"
Write-Host ""

Write-Host "=== CONNECTIVITY ===" -ForegroundColor Yellow
Write-Host -NoNewline "  Direct IP:  "
try { (Invoke-WebRequest "https://ifconfig.me" -TimeoutSec 5 -NoProxy).Content.Trim() } catch { "FAILED" }
Write-Host ""
Write-Host -NoNewline "  Squid IP:   "
try { (Invoke-WebRequest -Proxy "http://${PROXY_HOST}:${SQUID_PORT}" "https://ifconfig.me" -TimeoutSec 5).Content.Trim() } catch { "FAILED" }
Write-Host ""

Write-Host ""
Write-Host "============================================" -ForegroundColor Cyan
