@echo off
:: ============================================================
::  Proxy Setup — Windows Installer
::  Run as Administrator!
:: ============================================================

:: Check admin
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [!] Please right-click this file and select "Run as administrator"
    pause
    exit /b 1
)

echo ============================================
echo   Proxy Setup — Windows Installer
echo ============================================
echo.

:: Gather config
set /p PROXY_HOST="Proxy server IP or hostname: "
set /p SSH_USER="SSH username [root]: "
if "%SSH_USER%"=="" set SSH_USER=root
set /p TARGET_API_HOST="Target API host to tunnel [api.anthropic.com]: "
if "%TARGET_API_HOST%"=="" set TARGET_API_HOST=api.anthropic.com

echo.
echo Configuration:
echo   Server:    %SSH_USER%@%PROXY_HOST%
echo   API host:  %TARGET_API_HOST%
echo.

:: 1. Check OpenSSH
echo === 1. Checking OpenSSH ===
where ssh >nul 2>&1
if %errorlevel% neq 0 (
    echo   Installing OpenSSH Client...
    powershell -Command "Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0"
) else (
    echo   OpenSSH found.
)
echo.

:: 2. SSH Key
echo === 2. SSH Key ===
if exist "%USERPROFILE%\.ssh\id_ed25519" (
    echo   Key exists: %USERPROFILE%\.ssh\id_ed25519
) else (
    echo   Generating SSH key...
    ssh-keygen -t ed25519 -f "%USERPROFILE%\.ssh\id_ed25519" -N ""
)
echo.

echo   Copying key to server (enter password when prompted)...
type "%USERPROFILE%\.ssh\id_ed25519.pub" | ssh %SSH_USER%@%PROXY_HOST% "mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys"
echo.

:: 3. Create VPN directory
echo === 3. Creating VPN directory ===
if not exist "%USERPROFILE%\VPN" mkdir "%USERPROFILE%\VPN"
echo   Done.
echo.

:: 4. Generate scripts
echo === 4. Generating scripts ===

:: --- Proxy START.bat ---
(
echo @echo off
echo :: Auto-generated proxy starter
echo net session ^>nul 2^>^&1
echo if %%errorlevel%% neq 0 ^(
echo     powershell -Command "Start-Process '%%~f0' -Verb RunAs"
echo     exit /b
echo ^)
echo.
echo powershell -ExecutionPolicy Bypass -Command ^"^& {                                     ^^
echo $PROXY_HOST='%PROXY_HOST%';                                                            ^^
echo $SSH_USER='%SSH_USER%';                                                                ^^
echo $SQUID_PORT='3128';                                                                    ^^
echo $SOCKS_PORT='1080';                                                                    ^^
echo $SSH_KEY=\"$env:USERPROFILE\.ssh\id_ed25519\";                                         ^^
echo $TARGET_API_HOST='%TARGET_API_HOST%';                                                  ^^
echo cls;                                                                                   ^^
echo Write-Host '  PROXY START' -FG Cyan;                                                   ^^
echo Get-Process ssh -EA SilentlyContinue ^| Stop-Process -Force -EA SilentlyContinue;      ^^
echo Start-Sleep 1;                                                                         ^^
echo Write-Host '  Starting SOCKS5 tunnel...' -FG Yellow;                                   ^^
echo Start-Process -NoNewWindow ssh -ArgumentList @('-D',$SOCKS_PORT,'-N',                  ^^
echo   '-o','ServerAliveInterval=15','-o','ServerAliveCountMax=3',                          ^^
echo   '-o','ExitOnForwardFailure=yes','-o','StrictHostKeyChecking=no',                     ^^
echo   '-o','ConnectTimeout=10','-i',$SSH_KEY,\"$SSH_USER@$PROXY_HOST\"^);                  ^^
echo Start-Sleep 2;                                                                         ^^
echo Write-Host '  [OK] SOCKS5 on localhost:1080' -FG Green;                                ^^
echo Write-Host '  Starting API tunnel...' -FG Yellow;                                      ^^
echo Start-Process -NoNewWindow ssh -ArgumentList @('-L',                                   ^^
echo   \"443:${TARGET_API_HOST}:443\",'-N',                                                 ^^
echo   '-o','ServerAliveInterval=15','-o','ServerAliveCountMax=3',                          ^^
echo   '-o','ExitOnForwardFailure=yes','-o','StrictHostKeyChecking=no',                     ^^
echo   '-o','ConnectTimeout=10','-i',$SSH_KEY,\"$SSH_USER@$PROXY_HOST\"^);                  ^^
echo Start-Sleep 2;                                                                         ^^
echo Write-Host \"  [OK] API tunnel localhost:443 -^> ${TARGET_API_HOST}:443\" -FG Green;   ^^
echo $hf=\"$env:SystemRoot\System32\drivers\etc\hosts\";                                    ^^
echo $hc=Get-Content $hf -EA SilentlyContinue;                                             ^^
echo if ($hc -notmatch [regex]::Escape($TARGET_API_HOST^)^) {                              ^^
echo   Add-Content $hf \"127.0.0.1 $TARGET_API_HOST\";                                     ^^
echo   Write-Host '  [OK] Added hosts entry' -FG Green                                     ^^
echo };                                                                                     ^^
echo $rp='HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings';               ^^
echo Set-ItemProperty $rp ProxyEnable 1;                                                    ^^
echo Set-ItemProperty $rp ProxyServer \"socks=127.0.0.1:$SOCKS_PORT\";                     ^^
echo Set-ItemProperty $rp ProxyOverride 'localhost;127.0.0.1;*.local;192.168.*;10.*';       ^^
echo Write-Host '  [OK] System proxy enabled' -FG Green;                                   ^^
echo [Environment]::SetEnvironmentVariable('HTTP_PROXY',\"http://${PROXY_HOST}:3128\",'User'^); ^^
echo [Environment]::SetEnvironmentVariable('HTTPS_PROXY',\"http://${PROXY_HOST}:3128\",'User'^); ^^
echo [Environment]::SetEnvironmentVariable('NO_PROXY',\"localhost,127.0.0.1,*.local,$TARGET_API_HOST\",'User'^); ^^
echo Write-Host '  [OK] Env vars set' -FG Green;                                           ^^
echo Write-Host '';                                                                         ^^
echo Write-Host '  ALL DONE. Restart your browser.' -FG Cyan                               ^^
echo }^"
echo echo.
echo pause
) > "%USERPROFILE%\VPN\Proxy START.bat"

:: --- Proxy STOP.bat ---
(
echo @echo off
echo :: Auto-generated proxy stopper
echo powershell -ExecutionPolicy Bypass -Command ^"^& {                                     ^^
echo cls;                                                                                   ^^
echo Write-Host '  PROXY STOP' -FG Cyan;                                                    ^^
echo $p=Get-Process ssh -EA SilentlyContinue;                                               ^^
echo if ($p^) { $p ^| Stop-Process -Force; Write-Host '  Tunnels: STOPPED' -FG Green }     ^^
echo else { Write-Host '  Tunnels: were not running' -FG DarkGray };                        ^^
echo $rp='HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings';               ^^
echo Set-ItemProperty $rp ProxyEnable 0;                                                    ^^
echo Write-Host '  System proxy: DISABLED' -FG Green;                                       ^^
echo [Environment]::SetEnvironmentVariable('HTTP_PROXY',$null,'User'^);                     ^^
echo [Environment]::SetEnvironmentVariable('HTTPS_PROXY',$null,'User'^);                    ^^
echo [Environment]::SetEnvironmentVariable('NO_PROXY',$null,'User'^);                       ^^
echo Write-Host '  Env vars: CLEARED' -FG Green;                                            ^^
echo Write-Host '';                                                                         ^^
echo Write-Host '  PROXY OFF. Restart browser.' -FG Cyan                                   ^^
echo }^"
echo echo.
echo pause
) > "%USERPROFILE%\VPN\Proxy STOP.bat"

:: --- Proxy STATUS.bat ---
(
echo @echo off
echo :: Auto-generated proxy status checker
echo powershell -ExecutionPolicy Bypass -Command ^"^& {                                     ^^
echo cls;                                                                                   ^^
echo Write-Host '  PROXY STATUS' -FG Cyan;                                                  ^^
echo Write-Host '';                                                                         ^^
echo $s=Get-Process ssh -EA SilentlyContinue;                                               ^^
echo Write-Host '=== TUNNELS ===' -FG Yellow;                                               ^^
echo if ($s^) { Write-Host \"  SSH: $($s.Count^) running\" -FG Green }                     ^^
echo else { Write-Host '  SSH: NONE' -FG Red };                                             ^^
echo Write-Host '';                                                                         ^^
echo Write-Host '=== SYSTEM PROXY ===' -FG Yellow;                                          ^^
echo $rp='HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings';               ^^
echo $en=(Get-ItemProperty $rp^).ProxyEnable;                                               ^^
echo $sv=(Get-ItemProperty $rp^).ProxyServer;                                               ^^
echo Write-Host \"  Enabled: $(if ($en^) {'YES'} else {'NO'}^)\";                          ^^
echo Write-Host \"  Server: $sv\";                                                          ^^
echo Write-Host '';                                                                         ^^
echo Write-Host '=== ENVIRONMENT ===' -FG Yellow;                                           ^^
echo Write-Host \"  HTTP_PROXY: $([Environment]::GetEnvironmentVariable('HTTP_PROXY','User'^)^)\"; ^^
echo Write-Host \"  HTTPS_PROXY: $([Environment]::GetEnvironmentVariable('HTTPS_PROXY','User'^)^)\"; ^^
echo Write-Host '';                                                                         ^^
echo Write-Host '=== CONNECTIVITY ===' -FG Yellow;                                          ^^
echo Write-Host -NoNewline '  Direct: ';                                                    ^^
echo try{(Invoke-WebRequest 'https://ifconfig.me' -TimeoutSec 5 -NoProxy^).Content.Trim(^)}catch{'FAILED'}; ^^
echo Write-Host '';                                                                         ^^
echo Write-Host -NoNewline '  Squid: ';                                                     ^^
echo try{(Invoke-WebRequest -Proxy \"http://%PROXY_HOST%:3128\" 'https://ifconfig.me' -TimeoutSec 5^).Content.Trim(^)}catch{'FAILED'}; ^^
echo Write-Host ''                                                                          ^^
echo }^"
echo echo.
echo pause
) > "%USERPROFILE%\VPN\Proxy STATUS.bat"

echo   Generated: %%USERPROFILE%%\VPN\Proxy START.bat
echo   Generated: %%USERPROFILE%%\VPN\Proxy STOP.bat
echo   Generated: %%USERPROFILE%%\VPN\Proxy STATUS.bat
echo.

:: 5. Desktop shortcuts
echo === 5. Creating Desktop shortcuts ===
copy "%USERPROFILE%\VPN\Proxy START.bat" "%USERPROFILE%\Desktop\Proxy START.bat" >nul
copy "%USERPROFILE%\VPN\Proxy STOP.bat" "%USERPROFILE%\Desktop\Proxy STOP.bat" >nul
copy "%USERPROFILE%\VPN\Proxy STATUS.bat" "%USERPROFILE%\Desktop\Proxy STATUS.bat" >nul
echo   Proxy START  -^> Desktop
echo   Proxy STOP   -^> Desktop
echo   Proxy STATUS -^> Desktop
echo.

:: 6. Scheduled tasks for auto-start
echo === 6. Auto-start (Task Scheduler) ===
schtasks /Create /TN "ProxySOCKS5Tunnel" /TR "ssh -D 1080 -N -o ServerAliveInterval=15 -o ServerAliveCountMax=3 -o ExitOnForwardFailure=yes -o StrictHostKeyChecking=no -o ConnectTimeout=10 -i \"%USERPROFILE%\.ssh\id_ed25519\" %SSH_USER%@%PROXY_HOST%" /SC ONLOGON /RL HIGHEST /F >nul 2>&1
echo   SOCKS5 tunnel: auto-starts on login

schtasks /Create /TN "ProxyAPITunnel" /TR "ssh -L 443:%TARGET_API_HOST%:443 -N -o ServerAliveInterval=15 -o ServerAliveCountMax=3 -o ExitOnForwardFailure=yes -o StrictHostKeyChecking=no -o ConnectTimeout=10 -i \"%USERPROFILE%\.ssh\id_ed25519\" %SSH_USER%@%PROXY_HOST%" /SC ONSTART /RL HIGHEST /RU SYSTEM /F >nul 2>&1
echo   API tunnel: auto-starts on boot
echo.

:: Done
echo ============================================
echo   INSTALLATION COMPLETE
echo.
echo   Desktop shortcuts created:
echo     Proxy START  — start all tunnels
echo     Proxy STOP   — stop everything
echo     Proxy STATUS — check health
echo.
echo   Auto-start: tunnels restart on reboot
echo ============================================
echo.
pause
