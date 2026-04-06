$regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings"

Write-Host "======================================" -ForegroundColor Cyan
Write-Host "  PROXY STOP" -ForegroundColor Cyan
Write-Host "======================================" -ForegroundColor Cyan
Write-Host ""

Write-Host -NoNewline "  SSH tunnels:     "
$procs = Get-Process ssh -ErrorAction SilentlyContinue
if ($procs) {
  $procs | Stop-Process -Force -ErrorAction SilentlyContinue
  Write-Host "STOPPED" -ForegroundColor Green
} else {
  Write-Host "were not running" -ForegroundColor DarkGray
}

Write-Host -NoNewline "  System proxy:    "
Set-ItemProperty $regPath ProxyEnable 0
Write-Host "DISABLED" -ForegroundColor Green

Write-Host -NoNewline "  Env vars:        "
[Environment]::SetEnvironmentVariable("HTTP_PROXY", $null, "User")
[Environment]::SetEnvironmentVariable("HTTPS_PROXY", $null, "User")
[Environment]::SetEnvironmentVariable("NO_PROXY", $null, "User")
Write-Host "CLEARED" -ForegroundColor Green

Write-Host ""
Write-Host "======================================" -ForegroundColor Cyan
Write-Host "  PROXY OFF. Restart your browser." -ForegroundColor Green
Write-Host "======================================" -ForegroundColor Cyan
