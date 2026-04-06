# Release Notes

## v1.0.0 - Env-driven public-ready baseline

### Added

- Env configuration files:
  - `.env.example` (safe template)
  - `.env.local` (local runtime config; ignored by git)
- Public admin documentation:
  - `ADMIN_PROXY_SETUP_MAC_WINDOWS.md`
- Public repository README:
  - `README.md`
- Windows PowerShell launcher backends:
  - `launchers/windows/proxy-start.ps1`
  - `launchers/windows/proxy-stop.ps1`
  - `launchers/windows/proxy-status.ps1`
- Script templates for new deployments:
  - `scripts/templates/server/setup-squid.sh`
  - `scripts/templates/mac/proxy-on.sh`
  - `scripts/templates/mac/proxy-off.sh`
  - `scripts/templates/windows/proxy-on.ps1`
  - `scripts/templates/windows/proxy-off.ps1`

### Changed

- Converted core scripts to load settings from `.env.local`:
  - `scripts/setup-proxy.sh`
  - `scripts/socks-tunnel.sh`
  - `scripts/diagnose.sh`
  - `scripts/install-autostart.sh`
  - `scripts/fix-squid.sh`
  - `scripts/optimize-squid.sh`
  - `scripts/proxy-speedtest.sh`
  - `scripts/test-streaming.sh`
- Converted macOS launcher scripts to `.env.local`-driven configuration.
- Simplified Windows BAT launchers to call PowerShell scripts.
- Updated `.gitignore` to protect local secrets and common local artifacts.

### Validation

- Shell syntax checks passed for updated shell/command scripts (`bash -n`).
- Lint/diagnostic pass completed with no reported linter errors in updated files.

### Important for Public Publishing

This release introduces env-driven configuration, but several **legacy historical docs/configs** still contain sensitive real-world data and must be sanitized or removed before making the repository public.
