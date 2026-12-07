# Windows Initial Setup Script

`install_app.ps1` sets up Windows PCs for the branch offices. When it starts, it asks which of two jobs you're doing:

| | 1. New PC | 2. Reuse PC (no reformat) |
|---|---|---|
| winget | Installed if missing | Installed if missing |
| Apps (Chrome, PDF-XChange Editor, VLC, 7-Zip) | Installed if missing | Installed if missing, **otherwise updated to the latest version** |
| Microsoft 365 Apps | Installed if missing | Installed if missing, otherwise an Office update is started |
| Windows LAPS | Set up (Entra-joined, Win 11 24H2+) | Set up (Entra-joined, Win 11 24H2+) |
| Sysprep | — | **OOBE, no generalize** |
| Delete all users | — | **Yes, only if Sysprep succeeded** |
| Shut down | — | **Yes** |

You can run it again as often as you like. Anything already installed is skipped.

## Requirements

- Windows 10 or Windows 11, with an internet connection
- An **Administrator** PowerShell window, opened in a remote desktop session (AnyDesk, TeamViewer, etc.) because the script asks questions you need to answer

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

1. **Restart check.** If Windows updates are waiting for a restart, Sysprep would fail. The script tells you this and offers to restart. Reconnect after the restart and run the script again.
2. **Confirmation.** The script lists every local account and user profile it will delete if Sysprep succeeds, including the account you're signed in with. Type `yes` to go ahead. Anything else, or just pressing Enter, stops the script with nothing changed.

After you type `yes`, the rest runs on its own, in this order:

1. Apps, Office and LAPS.
2. **Sysprep** (OOBE, no generalize). It prepares the PC to start at the Windows setup screens, but doesn't shut it down yet.
3. **Delete users.** This only happens if Sysprep succeeded. If Sysprep fails, the script stops here and **no accounts are deleted**.
4. **Shut down.**

There's one exception to "runs on its own". Just before Sysprep, the script checks again whether Windows is waiting for a restart. If it is, it stops there and offers to restart.

### What gets deleted in scenario 2

- **Every local account**, including the one you're signed in with. Windows lets you delete that account while you're using it, and your session keeps working until the shutdown.
- **Every user profile folder** under `C:\Users`, including Microsoft Entra / work account profiles, along with all the files inside them.

What's kept:
- Windows' built-in accounts (Administrator, Guest, DefaultAccount, WDAGUtilityAccount)
- `lapsadmin`

Your own profile folder can't be deleted while you're signed in. The script leaves a one-time startup task, `SetupProfileCleanup`, that removes it the next time the PC starts and then deletes itself.

After Sysprep, the PC starts at the Windows setup screens (region, keyboard, account), so the next user can set it up themselves. The apps stay installed.

### How the script makes Sysprep more reliable

Just before running Sysprep, the script:
- **Stops Windows Update for now**, so it can't start installing something in the background before Sysprep runs. It comes back when the PC next starts.
- **Stops if Windows is waiting for a restart** for updates.
- **Fixes the "reserved storage" error.** It clears the Windows setting behind Sysprep error `0x800F0975` ("Audit mode cannot be turned on if reserved storage is in use").

After Sysprep, the script checks whether it worked before deleting anyone. See [If Sysprep fails](#if-sysprep-fails).

## If Sysprep fails

**No user accounts are deleted**, and the PC doesn't shut down. The script shows the last errors from Sysprep's log. Fix the cause (a restart often helps), then run the script again and choose 2.

Sysprep's full log is `C:\Windows\System32\Sysprep\Panther\setupact.log`, and the errors are in `setuperr.log` in the same folder. Common causes:

| Error in the log | Fix |
|---|---|
| `Audit mode cannot be turned on if reserved storage is in use` (`0x800F0975`) | The script normally fixes this itself. If you still see it, restart and run the script again. |
| `BitLocker` | Turn off BitLocker on drive C:, wait for it to finish decrypting, then run the script again. |

### If an account can't be deleted

Sysprep has already succeeded at this point, so the PC will still start at the setup screens. The script **doesn't shut down**, so you can see what went wrong. Delete the account in **Computer Management → Local Users and Groups**, then shut down with `Stop-Computer -Force`.

## Changing the app list

Edit the `$apps` line in the `# --- Settings ---` block at the top of the script, using winget package IDs:

```powershell
$apps = 'Google.Chrome', 'TrackerSoftware.PDF-XChangeEditor', 'VideoLAN.VLC', '7zip.7zip'
```

To find an app's ID, run `winget search <name>`. The step count and progress bar adjust automatically.

## Getting the LAPS password

Go to the Microsoft Entra admin center → **Devices** → **Local administrator password recovery**, and search for the device.

To sign in with it on the PC, choose **Other user** on the sign-in screen and type `.\lapsadmin` as the username.

## Things to know

- **Entra-joined PCs stay joined.** Sysprep without generalize doesn't remove the PC from Microsoft Entra ID or Intune. Remove it there first if it's going to someone in a different setup.
- **App failures don't stop the script.** If one app fails to install or update, the script shows a warning and carries on. Check the output.
- **Office updates finish in the background.** In scenario 2, the Office update starts, and if the PC shuts down before it's done, it picks up again after the next start.
- **Running from GitHub.** `irm | iex` runs whatever is in the repo at that moment. Only people you trust should be able to push to it.

## Version history

See [CHANGELOG.md](CHANGELOG.md).
