# Initial system setup. From an Administrator PowerShell:
#   irm https://raw.githubusercontent.com/<user>/<repo>/main/install_app.ps1 | iex
# Asks which scenario first: 1 = new PC, 2 = reuse a PC (Sysprep, then delete all users + shut down).
# Safe to rerun: anything already installed is skipped.
# See README.md for details and CHANGELOG.md for version history.

$version = '2.2.0'

# --- Settings ---
$apps = 'Google.Chrome', 'TrackerSoftware.PDF-XChangeEditor', 'VideoLAN.VLC', '7zip.7zip'

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) {
    throw 'Run this from an Administrator terminal.'
}

function Show-Step($n, $text) {
    $pct = [int](($n - 1) * 100 / $total)
    Write-Progress -Activity 'Initial setup' -Status "$pct% - step $n of ${total}: $text" -PercentComplete $pct
    Write-Host "`n[$pct%] Step $n of ${total}: $text" -ForegroundColor Cyan
}

# Local accounts and user profiles removed when reusing a PC.
# Kept: Windows built-in accounts (Administrator, Guest, DefaultAccount, WDAGUtilityAccount) and lapsadmin.
function Get-AccountsToRemove {
    $lapsSid = (Get-LocalUser -Name 'lapsadmin' -ErrorAction SilentlyContinue).SID.Value
    [pscustomobject]@{
        Users    = @(Get-LocalUser | Where-Object { $_.SID.Value -notmatch '-50[0134]$' -and $_.Name -ne 'lapsadmin' })
        Profiles = @(Get-CimInstance Win32_UserProfile | Where-Object {
                        -not $_.Special -and $_.SID -match '^S-1-(5-21|12-1)-' -and   # local, domain and Entra users
                        $_.SID -ne $lapsSid -and $_.LocalPath -notmatch '\\lapsadmin$' })
    }
}

# Things that make Sysprep fail until the PC has restarted.
function Get-SysprepBlockers {
    $wu = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion'
    if (Test-Path "$wu\Component Based Servicing\RebootPending")  { 'Windows updates are installed and waiting for a restart.' }
    if (Test-Path "$wu\WindowsUpdate\Auto Update\RebootRequired") { 'Windows Update is waiting for a restart.' }
}

# Stops before anything is deleted and offers to restart.
function Stop-ForRestart($reasons) {
    Write-Warning 'This PC needs a restart before Sysprep can run:'
    $reasons | ForEach-Object { Write-Host "  - $_" }
    Write-Host 'No users have been deleted. Restart, reconnect, and run the script again (choose 2).' -ForegroundColor Yellow
    if ((Read-Host 'Restart now? Type yes to restart, or no to stop [no]').Trim() -in 'yes', 'y') { Restart-Computer -Force }
}

# --- Choose scenario ---
Write-Host "Initial setup v$version" -ForegroundColor Cyan
Write-Host @'

Which setup is this?
  1. New PC    - install apps and Microsoft 365
  2. Reuse PC  - install/update apps, Sysprep (OOBE),
                 then delete ALL users and shut down
'@
do { $choice = (Read-Host 'Type 1 or 2').Trim() } until ($choice -in '1', '2')
$reuse = $choice -eq '2'

if ($reuse) {
    $sysprep = "$env:SystemRoot\System32\Sysprep\sysprep.exe"
    if (-not (Test-Path $sysprep)) { throw "Sysprep not found at $sysprep." }

    $blockers = @(Get-SysprepBlockers)
    if ($blockers) { Stop-ForRestart $blockers; return }

    $me   = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $plan = Get-AccountsToRemove
    Write-Host "`nAfter installing and updating, this runs Sysprep (OOBE, no generalize)." -ForegroundColor Yellow
    Write-Host 'Only if Sysprep succeeds, it then PERMANENTLY DELETES:' -ForegroundColor Yellow
    Write-Host '  Local accounts:'
    if (-not $plan.Users) { Write-Host '    (none)' }
    $plan.Users | ForEach-Object {
        Write-Host "    $($_.Name)$(if ($_.SID.Value -eq $me) { '   <- the account you are using now' })"
    }
    Write-Host '  User profiles (all files in them):'
    if (-not $plan.Profiles) { Write-Host '    (none)' }
    $plan.Profiles | ForEach-Object { Write-Host "    $($_.LocalPath)" }
    Write-Host '  ...and SHUTS DOWN the PC.' -ForegroundColor Yellow

    $answer = Read-Host "`nType yes to continue, or no to stop [no]"
    if ($answer.Trim() -notin 'yes', 'y') {
        Write-Host 'Stopped. Nothing was changed.'
        return
    }
    Write-Host 'Confirmed. The rest runs without further questions unless a restart is needed.' -ForegroundColor Green
}

$total = 1 + $apps.Count + 2 + $(if ($reuse) { 2 } else { 0 })   # winget, apps, M365, LAPS (+ Sysprep, users)
$n     = 0

# --- winget (App Installer) ---
$n++; Show-Step $n 'Checking winget'
if (Get-Command winget -ErrorAction SilentlyContinue) {
    Write-Host 'Already installed - skipping.'
} else {
    # On a fresh install App Installer is often present but not yet registered for this user.
    Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction SilentlyContinue
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        # Not present at all: install it with Microsoft's WinGet PowerShell module.
        # -AllUsers provisions it machine-wide, so Sysprep doesn't fail on a per-user app.
        Write-Host 'Installing winget...'
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        & { $ProgressPreference = 'SilentlyContinue'
            Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force | Out-Null
            Install-Module -Name Microsoft.WinGet.Client -Repository PSGallery -Force -AllowClobber
            Repair-WinGetPackageManager -AllUsers -Latest -Force }
        # -AllUsers provisions it for new users; register it for this user too.
        Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction SilentlyContinue
    }
    # Pick up the winget alias in this session.
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        throw 'winget could not be installed. Update "App Installer" from the Microsoft Store, then rerun this script.'
    }
    Write-Host 'winget installed.'
}

# --- Apps via winget ---
foreach ($id in $apps) {
    $n++; Show-Step $n "Installing $id"
    winget list -e --id $id --accept-source-agreements | Out-Null
    if ($LASTEXITCODE -ne 0) {
        winget install -e --id $id --scope machine --silent --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -ne 0) { Write-Warning "Install failed (winget exit code $LASTEXITCODE)." }
    } elseif (-not $reuse) {
        Write-Host 'Already installed - skipping.'
    } else {
        Write-Host 'Already installed - checking for updates...'
        winget upgrade -e --id $id --silent --accept-package-agreements --accept-source-agreements
        if     ($LASTEXITCODE -eq 0)           { Write-Host 'Updated to the latest version.' }
        elseif ($LASTEXITCODE -eq -1978335189) { Write-Host 'Already the latest version.' }   # 0x8A15002B: no update
        else   { Write-Warning "Update failed (winget exit code $LASTEXITCODE)." }
    }
}

# --- Microsoft 365 Apps for business (Business Standard), includes Teams ---
$n++; Show-Step $n 'Installing Microsoft 365 Apps + Teams (see the Office progress window)'
$c2r = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' -ErrorAction SilentlyContinue
if ($c2r.ProductReleaseIds -match 'O365BusinessRetail') {
    if ($reuse) {
        # Starts Office's own updater; it closes open Office apps and finishes in the background.
        Write-Host 'Already installed - starting an Office update.'
        Start-Process "$env:CommonProgramFiles\microsoft shared\ClickToRun\OfficeC2RClient.exe" '/update user updatepromptuser=false forceappshutdown=true displaylevel=false'
    } else {
        Write-Host 'Already installed - skipping.'
    }
} else {
    $odt = "$env:TEMP\odt"
    New-Item -ItemType Directory -Force $odt | Out-Null
    & { $ProgressPreference = 'SilentlyContinue'   # much faster download in Windows PowerShell
        Invoke-WebRequest 'https://officecdn.microsoft.com/pr/wsus/setup.exe' -OutFile "$odt\setup.exe" }
@'
<Configuration>
  <Add OfficeClientEdition="64" Channel="Current">
    <Product ID="O365BusinessRetail">
      <Language ID="MatchOS" />
    </Product>
  </Add>
  <Display Level="Full" AcceptEULA="TRUE" />
</Configuration>
'@ | Set-Content "$odt\config.xml"
    Start-Process "$odt\setup.exe" '/configure config.xml' -WorkingDirectory $odt -Wait
}

# --- Windows LAPS backed up to Microsoft Entra ID ---
$n++; Show-Step $n 'Configuring Windows LAPS'
if ((dsregcmd /status | Out-String) -notmatch 'AzureAdJoined\s*:\s*YES') {
    Write-Host 'Not Microsoft Entra joined - skipping LAPS.'
} elseif ([Environment]::OSVersion.Version.Build -lt 26100) {
    Write-Host 'LAPS account management needs Windows 11 24H2 or newer - skipping LAPS.'
} else {
    # Windows creates and manages a local admin "lapsadmin"; its password is backed up to Entra ID.
    $laps = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\LAPS'
    if (-not (Test-Path $laps)) { New-Item $laps -Force | Out-Null }   # -Force on an existing key wipes its values
    @{
        BackupDirectory                          = 1   # Microsoft Entra ID
        AutomaticAccountManagementEnabled        = 1
        AutomaticAccountManagementTarget         = 1   # custom account (not built-in Administrator)
        AutomaticAccountManagementNameOrPrefix   = 'lapsadmin'
        AutomaticAccountManagementRandomizeName  = 0
        AutomaticAccountManagementEnableAccount  = 1
        PasswordLength                           = 24
        PasswordComplexity                       = 4   # upper, lower, digits, symbols
        PasswordAgeDays                          = 30
        PostAuthenticationResetDelay             = 0   # 0 = no reset/sign-out after the account is used
    }.GetEnumerator() | ForEach-Object {
        $type = if ($_.Value -is [string]) { 'String' } else { 'DWord' }
        New-ItemProperty $laps -Name $_.Key -Value $_.Value -PropertyType $type -Force | Out-Null
    }
    # Hide lapsadmin from the sign-in screen (still usable via "Other user" / .\lapsadmin).
    $hide = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon\SpecialAccounts\UserList'
    if (-not (Test-Path $hide)) { New-Item $hide -Force | Out-Null }   # keeps other hidden accounts hidden
    New-ItemProperty $hide -Name 'lapsadmin' -Value 0 -PropertyType DWord -Force | Out-Null
    Invoke-LapsPolicyProcessing
    Write-Host 'LAPS enabled. Retrieve the password in Entra admin center > Devices > Local administrator password recovery.'
}

if (-not $reuse) {
    Write-Progress -Activity 'Initial setup' -Completed
    Write-Host "`n[100%] Setup complete!" -ForegroundColor Green
    return
}

# --- Reuse PC: make sure Sysprep can run BEFORE deleting anyone ---
# Stop Windows Update so it can't start new servicing (and claim reserved storage) before Sysprep.
Stop-Service wuauserv, UsoSvc -Force -ErrorAction SilentlyContinue
$blockers = @(Get-SysprepBlockers)
if ($blockers) { Stop-ForRestart $blockers; return }
# Fixes Sysprep error 0x800F0975 "Audit mode cannot be turned on if reserved storage is in use".
$rm = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\ReserveManager'
if ((Get-ItemProperty $rm -ErrorAction SilentlyContinue).ActiveScenario) {
    Set-ItemProperty $rm -Name ActiveScenario -Value 0 -Type DWord
    Write-Host 'Cleared the Windows reserved-storage flag so Sysprep can run.'
}

# --- Reuse PC: Sysprep to OOBE (no generalize), but don't shut down yet ---
# /quit instead of /shutdown: if Sysprep fails, we stop here and no accounts are deleted.
$n++; Show-Step $n 'Running Sysprep (OOBE)'
$tag = "$env:SystemRoot\System32\Sysprep\Sysprep_succeeded.tag"
Remove-Item $tag -Force -ErrorAction SilentlyContinue   # so an old tag can't fake a success
Start-Process $sysprep -ArgumentList '/oobe', '/quit' -Wait
if (-not (Test-Path $tag)) {
    Write-Progress -Activity 'Initial setup' -Completed
    Write-Warning 'Sysprep FAILED. No user accounts were deleted.'
    Write-Host 'Last errors from C:\Windows\System32\Sysprep\Panther\setuperr.log:'
    Get-Content "$env:SystemRoot\System32\Sysprep\Panther\setuperr.log" -Tail 10 -ErrorAction SilentlyContinue
    Write-Host "`nFix the error above (restarting often helps), then run the script again and choose 2." -ForegroundColor Yellow
    return
}
Write-Host 'Sysprep succeeded. The PC will start at the Windows setup screens next time.'

# --- Reuse PC: delete all users (only reached if Sysprep succeeded) ---
$n++; Show-Step $n 'Deleting user accounts and profiles'
$plan     = Get-AccountsToRemove
$deferred = @()
foreach ($p in $plan.Profiles) {
    if ($p.Loaded) {
        $deferred += $p.SID; Write-Host "  $($p.LocalPath) is in use - removed on next start-up."; continue
    }
    try   { Remove-CimInstance $p -ErrorAction Stop; Write-Host "  Deleted profile $($p.LocalPath)" }
    catch { $deferred += $p.SID; Write-Host "  $($p.LocalPath) couldn't be deleted now - retried on next start-up." }
}
$userErrors = 0
foreach ($u in $plan.Users) {
    # Works even for the signed-in account; the current session keeps running until shutdown.
    try   { Remove-LocalUser -SID $u.SID -ErrorAction Stop; Write-Host "  Deleted account $($u.Name)" }
    catch { $userErrors++; Write-Warning "Couldn't delete account $($u.Name): $($_.Exception.Message)" }
}
if ($deferred) {
    # One-time SYSTEM task: removes the in-use profiles at next start-up, then deletes itself.
    $dir = "$env:ProgramData\SetupProfileCleanup"
    New-Item -ItemType Directory -Force $dir | Out-Null
    $cleanup = @'
$sids = @(__SIDS__)
Get-CimInstance Win32_UserProfile | Where-Object { $sids -contains $_.SID } | Remove-CimInstance -ErrorAction SilentlyContinue
if (-not (Get-CimInstance Win32_UserProfile | Where-Object { $sids -contains $_.SID })) {
    Unregister-ScheduledTask -TaskName 'SetupProfileCleanup' -Confirm:$false
    Remove-Item '__DIR__' -Recurse -Force
}
'@
    $cleanup.Replace('__SIDS__', (($deferred | ForEach-Object { "'$_'" }) -join ',')).Replace('__DIR__', $dir) |
        Set-Content "$dir\cleanup.ps1"
    Register-ScheduledTask -TaskName 'SetupProfileCleanup' -User 'SYSTEM' -RunLevel Highest -Force `
        -Trigger (New-ScheduledTaskTrigger -AtStartup) `
        -Action  (New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$dir\cleanup.ps1`"") |
        Out-Null
}

# --- Reuse PC: shut down ---
Write-Progress -Activity 'Initial setup' -Completed
if ($userErrors) {
    # Sysprep is already done, so the PC still starts at the setup screens; leave it on so you can check.
    Write-Warning "$userErrors account(s) couldn't be deleted (see above). The PC was NOT shut down."
    Write-Host 'Delete them in Computer Management > Local Users and Groups, then run:  Stop-Computer -Force' -ForegroundColor Yellow
    return
}
Write-Host "`n[100%] Done. Shutting down - your remote session will disconnect." -ForegroundColor Green
Stop-Computer -Force
