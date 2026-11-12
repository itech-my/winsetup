# Initial system setup. From an Administrator PowerShell:
#   irm https://raw.githubusercontent.com/<user>/<repo>/main/install_app.ps1 | iex
# Safe to rerun: anything already installed is skipped.

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) {
    throw 'Run this from an Administrator terminal.'
}

$apps  = 'Google.Chrome', 'Zoom.Zoom', 'VideoLAN.VLC', '7zip.7zip'
$total = $apps.Count + 2   # apps + Microsoft 365 + LAPS
$n     = 0

function Show-Step($n, $text) {
    $pct = [int](($n - 1) * 100 / $total)
    Write-Progress -Activity 'Initial setup' -Status "$pct% - step $n of ${total}: $text" -PercentComplete $pct
    Write-Host "`n[$pct%] Step $n of ${total}: $text" -ForegroundColor Cyan
}

# --- Apps via winget ---
foreach ($id in $apps) {
    $n++; Show-Step $n "Installing $id"
    winget list -e --id $id --accept-source-agreements | Out-Null
    if ($LASTEXITCODE -eq 0) { Write-Host 'Already installed - skipping.'; continue }
    winget install -e --id $id --silent --accept-package-agreements --accept-source-agreements
}

# --- Microsoft 365 Apps for business (Business Standard), includes Teams ---
$n++; Show-Step $n 'Installing Microsoft 365 Apps + Teams (see the Office progress window)'
$c2r = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' -ErrorAction SilentlyContinue
if ($c2r.ProductReleaseIds -match 'O365BusinessRetail') {
    Write-Host 'Already installed - skipping.'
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

Write-Progress -Activity 'Initial setup' -Completed
Write-Host "`n[100%] Setup complete!" -ForegroundColor Green
