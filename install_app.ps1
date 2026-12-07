# Initial system setup. From an Administrator PowerShell:
#   irm https://raw.githubusercontent.com/<user>/<repo>/main/install_app.ps1 | iex
# Asks which scenario first: 1 = new PC, 2 = reuse a PC (deletes all users, Sysprep + shut down).
# Safe to rerun: anything already installed is skipped.
# See README.md for details and CHANGELOG.md for version history.

$version = '2.0.0'

# --- Settings ---
$repo        = 'https://raw.githubusercontent.com/<user>/<repo>/main'
$apps        = 'Google.Chrome', 'TrackerSoftware.PDF-XChangeEditor', 'VideoLAN.VLC', '7zip.7zip'
$printerName = 'KONICA MINOLTA bizhub C308 PCL (192.168.0.50) UPD'
$printerIP   = '192.168.0.50'
$driverName  = 'KONICA MINOLTA Universal PCL'   # must match the model name inside the driver's .inf
$driverZip   = "$repo/drivers/KONICA_MINOLTA_Universal_PCL.zip"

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
                        $_.SID -ne $lapsSid -and (Split-Path $_.LocalPath -Leaf) -ne 'lapsadmin' })
    }
}

# --- Choose scenario ---
Write-Host "Initial setup v$version" -ForegroundColor Cyan
Write-Host @'

Which setup is this?
  1. New PC    - install apps, Microsoft 365 and the printer
  2. Reuse PC  - install/update apps, add the printer if missing,
                 delete ALL users, then Sysprep (OOBE) and shut down
'@
do { $choice = (Read-Host 'Type 1 or 2').Trim() } until ($choice -in '1', '2')
$reuse = $choice -eq '2'

if ($reuse) {
    $sysprep = "$env:SystemRoot\System32\Sysprep\sysprep.exe"
    if (-not (Test-Path $sysprep)) { throw "Sysprep not found at $sysprep." }

    $me   = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $plan = Get-AccountsToRemove
    Write-Host "`nAfter installing and updating, this will PERMANENTLY DELETE:" -ForegroundColor Yellow
    Write-Host '  Local accounts:'
    if (-not $plan.Users) { Write-Host '    (none)' }
    $plan.Users | ForEach-Object {
        Write-Host "    $($_.Name)$(if ($_.SID.Value -eq $me) { '   <- the account you are using now' })"
    }
    Write-Host '  User profiles (all files in them):'
    if (-not $plan.Profiles) { Write-Host '    (none)' }
    $plan.Profiles | ForEach-Object { Write-Host "    $($_.LocalPath)" }
    Write-Host '  ...then run Sysprep (OOBE, no generalize) and SHUT DOWN the PC.' -ForegroundColor Yellow

    $answer = Read-Host "`nType yes to continue, or no to stop [no]"
    if ($answer.Trim() -notin 'yes', 'y') {
        Write-Host 'Stopped. Nothing was changed.'
        return
    }
    Write-Host 'Confirmed. The rest runs without further questions.' -ForegroundColor Green
}

$total = 1 + $apps.Count + 3 + $(if ($reuse) { 2 } else { 0 })   # winget, apps, M365, printer, LAPS (+ users, Sysprep)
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

# --- Printer: KONICA MINOLTA Universal PCL on a Standard TCP/IP port (RAW 9100, SNMP public/1) ---
$n++; Show-Step $n "Adding printer $printerName"
$ipPorts  = @(Get-PrinterPort | Where-Object { $_.PrinterHostAddress -eq $printerIP } | ForEach-Object Name)
$existing = Get-Printer | Where-Object { $_.Name -eq $printerName -or $_.PortName -in $ipPorts }
if ($existing) {
    Write-Host "Already installed ($($existing[0].Name)) - skipping."
} else {
    try {
        if (-not (Get-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue)) {
            Write-Host 'Downloading and installing the driver...'
            $drv = "$env:TEMP\km_upd"
            Remove-Item $drv -Recurse -Force -ErrorAction SilentlyContinue
            New-Item -ItemType Directory -Force $drv | Out-Null
            & { $ProgressPreference = 'SilentlyContinue'
                Invoke-WebRequest $driverZip -OutFile "$drv.zip"
                Expand-Archive "$drv.zip" $drv -Force }
            pnputil /add-driver "$drv\*.inf" /subdirs /install | Out-Null
            Add-PrinterDriver -Name $driverName -ErrorAction Stop
        }
        $portName = "IP_$printerIP"
        if (-not (Get-PrinterPort -Name $portName -ErrorAction SilentlyContinue)) {
            Add-PrinterPort -Name $portName -PrinterHostAddress $printerIP -PortNumber 9100 -SNMP 1 -SNMPCommunity 'public' -ErrorAction Stop
        }
        Add-Printer -Name $printerName -DriverName $driverName -PortName $portName -ErrorAction Stop
        Write-Host 'Printer added.'
    } catch {
        Write-Warning "Printer not added: $($_.Exception.Message)"
    }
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
    New-Item $laps -Force | Out-Null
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
    New-Item $hide -Force | Out-Null
    New-ItemProperty $hide -Name 'lapsadmin' -Value 0 -PropertyType DWord -Force | Out-Null
    Invoke-LapsPolicyProcessing
    Write-Host 'LAPS enabled. Retrieve the password in Entra admin center > Devices > Local administrator password recovery.'
}

if (-not $reuse) {
    Write-Progress -Activity 'Initial setup' -Completed
    Write-Host "`n[100%] Setup complete!" -ForegroundColor Green
    return
}

# --- Reuse PC: delete all users ---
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
foreach ($u in $plan.Users) {
    # Works even for the signed-in account; the current session keeps running until shutdown.
    try   { Remove-LocalUser -SID $u.SID -ErrorAction Stop; Write-Host "  Deleted account $($u.Name)" }
    catch { Write-Warning "Couldn't delete account $($u.Name): $($_.Exception.Message)" }
}
if ($deferred) {
    # One-time SYSTEM task: removes the in-use profiles at next start-up, then deletes itself.
    $dir = "$env:ProgramData\SetupProfileCleanup"
    New-Item -ItemType Directory -Force $dir | Out-Null
    @'
$sids = @(__SIDS__)
Get-CimInstance Win32_UserProfile | Where-Object { $sids -contains $_.SID } | Remove-CimInstance -ErrorAction SilentlyContinue
if (-not (Get-CimInstance Win32_UserProfile | Where-Object { $sids -contains $_.SID })) {
    Unregister-ScheduledTask -TaskName 'SetupProfileCleanup' -Confirm:$false
    Remove-Item '__DIR__' -Recurse -Force
}
'@.Replace('__SIDS__', (($deferred | ForEach-Object { "'$_'" }) -join ',')).Replace('__DIR__', $dir) |
        Set-Content "$dir\cleanup.ps1"
    Register-ScheduledTask -TaskName 'SetupProfileCleanup' -User 'SYSTEM' -RunLevel Highest -Force `
        -Trigger (New-ScheduledTaskTrigger -AtStartup) `
        -Action  (New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$dir\cleanup.ps1`"") |
        Out-Null
}

# --- Reuse PC: Sysprep to OOBE (no generalize) and shut down ---
$n++; Show-Step $n 'Running Sysprep (OOBE) - the PC will shut down'
Write-Progress -Activity 'Initial setup' -Completed
Start-Process $sysprep -ArgumentList '/oobe', '/shutdown'
Write-Host "`nSysprep started. The PC shuts down when it finishes and your remote session will disconnect." -ForegroundColor Green
Write-Host 'If it fails, see C:\Windows\System32\Sysprep\Panther\setupact.log'
