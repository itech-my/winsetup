# Changelog

All notable changes to `install_app.ps1` are listed here. The script's version is shown in the `$version` line near the top of the script and printed when it starts.

## [2.2.0] - 2026-12-07

### Changed
- Scenario 2: the order is now **Sysprep → delete users → shut down**. Sysprep runs with `/oobe /quit`, so it doesn't shut down by itself. If Sysprep fails, the script stops and **no user accounts are deleted**.
- Scenario 2: if any account can't be deleted, the PC isn't shut down, so you can check what went wrong.

### Fixed
- An old `Sysprep_succeeded.tag` file left over from an earlier run could make a failed Sysprep look successful. The script now deletes it before running Sysprep.
- winget installed through the `Microsoft.WinGet.Client` module was set up for all new users but not for the current user, so the app steps could fail. The script now sets it up for the current user too.
- A failed winget install now shows a warning. Before, it failed silently.
- Registry keys for LAPS and for hiding `lapsadmin` from the sign-in screen are now only created if they don't already exist. Re-creating an existing key wiped the values already in it, such as other accounts hidden from the sign-in screen.
- Building the list of profiles to delete could show an error if a profile had no folder path.
- The cleanup-task code now stores its text in a variable first, instead of calling a method directly on a multi-line string. This is simpler and doesn't depend on less common syntax.

## [2.1.0] - 2026-12-07

### Removed
- Printer installation, along with the printer and driver settings (`$repo`, `$printerName`, `$printerIP`, `$driverName`, `$driverZip`). The driver zip is no longer needed in the repo.

### Fixed
- Scenario 2: Sysprep failed with `0x800F0975` "Audit mode cannot be turned on if reserved storage is in use". The script now stops Windows Update and clears the reserved-storage flag before running Sysprep.

### Added
- Scenario 2: checks whether Windows is waiting for a restart for updates, both before the confirmation prompt and again just before deleting users. If it is, the script stops **without deleting anyone** and offers to restart.
- Scenario 2: after Sysprep, checks whether it succeeded. If it failed, shows the last errors from `setuperr.log` and recovery steps (the user accounts are already gone at that point).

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
