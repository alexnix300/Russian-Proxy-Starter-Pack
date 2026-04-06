param(
  [Parameter(Mandatory = $true)][string]$ProxyHost,
  [Parameter(Mandatory = $false)][int]$ProxyPort = 3128
)

$proxy = "$ProxyHost`:$ProxyPort"
$noProxy = "localhost;127.0.0.1;*.local;192.168.*;10.*;172.16.*"

Write-Host "Enabling Windows proxy: $proxy"

# WinINET proxy (used by most GUI apps and browsers honoring system settings)
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -Name ProxyServer -Value $proxy
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -Name ProxyEnable -Value 1
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -Name ProxyOverride -Value $noProxy

# User environment variables (for CLI tools)
[Environment]::SetEnvironmentVariable("HTTP_PROXY", "http://$proxy", "User")
[Environment]::SetEnvironmentVariable("HTTPS_PROXY", "http://$proxy", "User")
[Environment]::SetEnvironmentVariable("NO_PROXY", $noProxy.Replace(";", ","), "User")

# WinHTTP proxy (used by some Windows services/tools)
netsh winhttp import proxy source=ie | Out-Null

Write-Host "Proxy enabled."
Write-Host "Open a new terminal session for updated environment variables."
