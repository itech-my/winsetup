# Changelog

All notable changes to `install_app.ps1` are listed here. The script's version is shown in the `$version` line near the top of the script and printed when it starts.

## [2.0.0] - 2026-12-07

### Added
- The script now asks at the start which scenario you're running: **1. New PC** or **2. Reuse PC**.
- Adds the KONICA MINOLTA Universal PCL printer (`192.168.0.50`, RAW 9100, SNMP `public`/1), installing the driver from `drivers/KONICA_MINOLTA_Universal_PCL.zip` in this repo. Skipped if the printer already exists.
- Scenario 2: apps that are already installed are updated to the latest version with `winget upgrade`, and an Office update is started.
- Scenario 2: deletes all local accounts (including the one you're signed in with) and all user profiles. Keeps the built-in accounts and `lapsadmin`. Profiles that are in use are removed by a one-time startup task.
- Scenario 2: runs Sysprep `/oobe /shutdown` (no generalize).
- Scenario 2: lists what will be deleted and asks you to confirm once, at the start (default no). After that it runs unattended.
- A settings block at the top of the script (`$repo`, `$apps`, printer and driver values).

### Changed
- The Sysprep prompt at the end was removed. Scenario 1 no longer runs Sysprep, and scenario 2 runs it automatically once you've confirmed.

## [1.1.0] - 2026-12-07

### Added
- The script now checks for winget before installing apps. If winget is missing, it registers App Installer, or installs it for all users with Microsoft's `Microsoft.WinGet.Client` module.
- PDF-XChange Editor (`TrackerSoftware.PDF-XChangeEditor`).
- A final prompt that offers to run Sysprep (`/oobe /reboot`). It only runs if you type `yes`. The default is no.
- The version number is printed when the script starts.
- README.md and CHANGELOG.md.

### Removed
- Zoom (`Zoom.Zoom`).

## [1.0.0] - 2026-11-12

### Added
- First release: admin check and progress display.
- Installs Google Chrome, Zoom, VLC and 7-Zip with winget.
- Installs Microsoft 365 Apps for business (64-bit, Current Channel) with the Office Deployment Tool.
- Sets up Windows LAPS (managed `lapsadmin` account, password backed up to Entra ID) on Entra-joined Windows 11 24H2+ PCs.
