# Windows Initial Setup Script

`install_app.ps1` sets up Windows PCs for the branch offices. When it starts, it asks which of two jobs you're doing:

| | 1. New PC | 2. Reuse PC (no reformat) |
|---|---|---|
| winget | Installed if missing | Installed if missing |
| Apps (Chrome, PDF-XChange Editor, VLC, 7-Zip) | Installed if missing | Installed if missing, **otherwise updated to the latest version** |
| Microsoft 365 Apps | Installed if missing | Installed if missing, otherwise an Office update is started |
| KONICA MINOLTA printer | Added if missing | Added if missing |
| Windows LAPS | Set up (Entra-joined, Win 11 24H2+) | Set up (Entra-joined, Win 11 24H2+) |
| Delete all users | — | **Yes** |
| Sysprep | — | **OOBE, no generalize, then shut down** |

You can run it again as often as you like. Anything already installed is skipped.

## Requirements

- Windows 10 or Windows 11, with an internet connection
- An **Administrator** PowerShell window, opened in a remote desktop session (AnyDesk, TeamViewer, etc.) because the script asks questions you need to answer
- The printer driver zip uploaded to this repo (see [Printer driver setup](#printer-driver-setup))

## How to run

1. Connect to the PC with your remote desktop tool.
2. Open PowerShell as Administrator (Start → type `PowerShell` → **Run as administrator**).
3. Run:

   ```powershell
   irm https://raw.githubusercontent.com/<user>/<repo>/main/install_app.ps1 | iex
   ```

   If you get an execution policy error, run this first in the same window:

   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
   ```

4. Type **1** (new PC) or **2** (reuse PC).

### Scenario 2: what you'll be asked

Right after you choose **2**, the script lists every local account and user profile it's going to delete, including the account you're signed in with. Then it asks you to type `yes`.

- **`yes`**: everything else runs without any more questions. It installs and updates the apps, adds the printer, deletes the users, runs Sysprep and shuts the PC down. You don't need to stay at the screen.
- **anything else, or just Enter**: the script stops and nothing is changed.

### What gets deleted in scenario 2

- **Every local account**, including the one you're signed in with. Windows lets you delete that account while you're using it, and your session keeps working until the shutdown.
- **Every user profile folder** under `C:\Users`, including Microsoft Entra / work account profiles, along with all the files inside them.

What's kept:
- Windows' built-in accounts (Administrator, Guest, DefaultAccount, WDAGUtilityAccount)
- `lapsadmin`

Your own profile folder can't be deleted while you're signed in. The script leaves a one-time startup task, `SetupProfileCleanup`, that removes it the next time the PC starts and then deletes itself.

After Sysprep, the PC starts at the Windows setup screens (region, keyboard, account), so the next user can set it up themselves. The apps and printer stay installed.

## Printer driver setup

Windows doesn't include the KONICA MINOLTA driver, so the script downloads it from this repo. You only need to do this once:

1. Download **KONICA MINOLTA Universal Printer Driver (PCL)** for Windows x64 from the Konica Minolta website and extract it.
2. Find the folder that contains the driver's `.inf` file. Zip the **contents** of that folder, so the `.inf` ends up at or near the top of the zip.
3. Upload the zip to this repo as `drivers/KONICA_MINOLTA_Universal_PCL.zip`.
4. Open the `.inf` in Notepad and check the model name. It should be `KONICA MINOLTA Universal PCL`. If it's different, change `$driverName` near the top of the script to match exactly.

The printer is set up to match the current office setup:

| Setting | Value |
|---|---|
| Printer name | `KONICA MINOLTA bizhub C308 PCL (192.168.0.50) UPD` |
| Driver | `KONICA MINOLTA Universal PCL` |
| Port | `IP_192.168.0.50`, Standard TCP/IP, RAW, port 9100 |
| SNMP | Enabled, community `public`, device index 1 |

The printer is treated as already installed if either a printer with that name exists, or any printer already uses a port pointing at 192.168.0.50.

## Changing settings

Everything you might need to change is in the `# --- Settings ---` block at the top of the script:

| Setting | What it is |
|---|---|
| `$repo` | Base URL of this repo, used to download the driver zip. Replace `<user>/<repo>`. |
| `$apps` | winget package IDs to install. Run `winget search <name>` to find one. |
| `$printerName`, `$printerIP` | Printer name and IP address |
| `$driverName`, `$driverZip` | Driver model name (must match the `.inf`) and where the zip is |

## Getting the LAPS password

Go to the Microsoft Entra admin center → **Devices** → **Local administrator password recovery**, and search for the device.

To sign in with it on the PC, choose **Other user** on the sign-in screen and type `.\lapsadmin` as the username.

## Things to know

- **Make sure there's a way back in.** In scenario 2, if Sysprep fails after the users are deleted, the PC may be left with only `lapsadmin`, and only if LAPS is set up. Watch the output before you disconnect.
- **If Sysprep fails**, check `C:\Windows\System32\Sysprep\Panther\setupact.log`. A common cause is BitLocker being turned on for drive C:.
- **Entra-joined PCs stay joined.** Sysprep without generalize doesn't remove the PC from Microsoft Entra ID or Intune. Remove it there first if it's going to someone in a different setup.
- **App failures don't stop the script.** If one app fails to install or update, the script carries on. Check the output.
- **Office updates finish in the background.** In scenario 2, the Office update starts, and if the PC shuts down before it's done, it picks up again after the next start.
- **Running from GitHub.** `irm | iex` runs whatever is in the repo at that moment. Only people you trust should be able to push to it.

## Version history

See [CHANGELOG.md](CHANGELOG.md).
