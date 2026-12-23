#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Install GLPI Agent on Windows and link it to the ns8-glpi module. The Enrollment page of the module
# shows the command to run, with the tag of its own release in the URL:
#
#   & { $env:GLPI_AGENT_SECRET='<secret>'; try { & ([scriptblock]::Create((irm https://raw.githubusercontent.com/stephdl/ns8-glpi/<tag>/scripts/enroll.ps1))) -Server <url> -ClientId <id> -Tag <tag> -Fingerprint <sha256$...> } finally { Remove-Item Env:GLPI_AGENT_SECRET -ErrorAction SilentlyContinue } }
#
# Run it in PowerShell as administrator. With -User instead of -ClientId, the secret is the basic
# authentication password. The secret comes from the environment, so it does not show in the
# process list. Running it again only updates the configuration: use it after a secret
# regeneration.
#
# With -Update, it needs no secret and leaves the settings alone: it only installs another agent
# version, then sends an inventory. It returns at once when the version is already there.

param(
    [string]$Server = "",
    [string]$ClientId = "",
    [string]$User = "",
    [string]$Tag = "",
    [string]$Fingerprint = "",
    [string]$HttpdTrust = "",
    [switch]$Deploy,
    [switch]$Update,
    # renovate: datasource=github-releases packageName=glpi-project/glpi-agent
    [string]$Version = "1.21"
)

# SHA-256 of the default version, in the format of the list published with each release. The file
# name holds the version, so a line never applies to another version.
$checksums = @"
152bd777abc5a6d0e8a1f163af25c6b8c166f47895d115076b480863a5f0de6c  GLPI-Agent-1.21-x64.msi
"@

$ErrorActionPreference = "Stop"

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "run PowerShell as administrator"
}
if (-not $Update -and -not $Server) { throw "-Server is required" }
if (($ClientId -or $User) -and -not $env:GLPI_AGENT_SECRET) { throw "set GLPI_AGENT_SECRET" }

# The agent reads its settings from this registry key, the MSI properties write the same values
$settings = [ordered]@{ "server" = $Server }
if ($Tag) { $settings["tag"] = $Tag }
if ($ClientId) {
    $settings["oauth-client-id"] = $ClientId
    $settings["oauth-client-secret"] = $env:GLPI_AGENT_SECRET
} elseif ($User) {
    $settings["user"] = $User
    $settings["password"] = $env:GLPI_AGENT_SECRET
}
# A pinned fingerprint is trusted besides the normal check: a Let's Encrypt certificate still passes
if ($Fingerprint) { $settings["ssl-fingerprint"] = $Fingerprint }
# Lets GLPI ask for an inventory now, from this server only
if ($HttpdTrust) { $settings["httpd-trust"] = $HttpdTrust }

$agentDir = "$env:ProgramFiles\GLPI-Agent"
# perl\bin\glpi-agent.exe is the service's renamed perl.exe: --version gives the Perl version
$agent = "$agentDir\glpi-agent.bat"
$key = "HKLM:\SOFTWARE\GLPI-Agent"

# The hash of a file in "<sha256>  <file name>" lines, nothing when the file is not there
function Find-Checksum([string]$Text, [string]$Name) {
    foreach ($line in $Text -split "`r?`n") {
        $fields = $line.Trim() -split "\s+"
        if ($fields.Count -eq 2 -and $fields[1] -ceq $Name) { return $fields[0] }
    }
    return ""
}

# "GLPI Agent (1.21-1)" gives 1.21, nothing when the agent is missing
function Get-AgentVersion {
    if (-not (Test-Path $agent)) { return "" }
    $text = & $agent --version 2>$null | Out-String
    if ($text -match "GLPI Agent \(([0-9][0-9.]*)[-)]") { return $Matches[1] }
    return ""
}

$current = Get-AgentVersion
# 7z comes with the deploy feature only
$hasDeploy = Test-Path "$agentDir\perl\bin\7z.exe"
if ($Update) {
    if (-not $current) { throw "GLPI Agent is not installed: use the install command of the Enrollment page" }
    if ($current -eq $Version) {
        Write-Host "GLPI Agent $Version is already installed"
        return
    }
}

if ($current -ne $Version -or ($Deploy -and -not $hasDeploy)) {
    # Kept aside: a MSI upgrade may write its defaults over the settings of the agent
    $saved = @{}
    if (Test-Path $key) {
        $item = Get-Item $key
        foreach ($name in $item.GetValueNames()) { $saved[$name] = $item.GetValue($name) }
    }
    $releases = "https://github.com/glpi-project/glpi-agent/releases/download/$Version"
    $msiName = "GLPI-Agent-$Version-x64.msi"
    # Private folder, so the installer cannot change between its check and its run. Standard users
    # cannot write in Program Files, and New-Item fails if the folder already exists
    $dir = New-Item -ItemType Directory -Path (Join-Path $env:ProgramFiles "glpi-agent-$([IO.Path]::GetRandomFileName())")
    try {
        $acl = New-Object Security.AccessControl.DirectorySecurity
        $acl.SetAccessRuleProtection($true, $false)
        foreach ($sid in @("S-1-5-32-544", "S-1-5-18")) {
            $who = New-Object Security.Principal.SecurityIdentifier($sid)
            $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($who, "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")))
        }
        Set-Acl -Path $dir.FullName -AclObject $acl
        $msi = Join-Path $dir.FullName $msiName
        Invoke-WebRequest -UseBasicParsing -OutFile $msi -Uri "$releases/$msiName"
        # Another version than the default one uses the list published with its release: a weaker
        # check, because the list comes from the same place as the installer
        $expected = Find-Checksum $checksums $msiName
        $source = "this script"
        $reason = ""
        if (-not $expected) {
            $source = "the list published with the release"
            $list = Join-Path $dir.FullName "glpi-agent-$Version.sha256"
            # GitHub serves the list as binary data: saved to a file, it reads back as text
            try {
                Invoke-WebRequest -UseBasicParsing -OutFile $list -Uri "$releases/glpi-agent-$Version.sha256"
                $expected = Find-Checksum (Get-Content -Raw $list) $msiName
            } catch {
                $reason = ", the list download failed: $($_.Exception.Message)"
            }
        }
        if (-not $expected) { throw "no checksum found for $msiName, it was not installed$reason" }
        # Get-FileHash gives upper case, -ne ignores the case
        if ((Get-FileHash -Algorithm SHA256 -Path $msi).Hash -ne $expected) {
            throw "wrong checksum for $msiName, it was not installed"
        }
        Write-Host "Checksum of $msiName verified with $source"
        # Start-Process joins an argument array without quotes: one string keeps paths with spaces whole
        $arguments = "/i `"$msi`" /quiet /norestart"
        # Deploy and collect tasks are not installed by default since agent 1.8: an update keeps them
        if ($Deploy -or $hasDeploy) { $arguments += " ADDLOCAL=feat_DEPLOY,feat_COLLECT" }
        $process = Start-Process msiexec.exe -Wait -PassThru -ArgumentList $arguments
    } finally {
        Remove-Item -Recurse -Force -Path $dir.FullName -ErrorAction SilentlyContinue
    }
    # 3010: installed, a restart is needed to finish
    if ($process.ExitCode -ne 0 -and $process.ExitCode -ne 3010) {
        throw "the GLPI Agent installer failed with exit code $($process.ExitCode)"
    }
    if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
    foreach ($name in $saved.Keys) { Set-ItemProperty -Path $key -Name $name -Value $saved[$name] }
    $now = Get-AgentVersion
    if ($now -ne $Version) { throw "GLPI Agent $Version did not install, $now is there" }
}

if (-not $Update) {
    if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
    foreach ($name in $settings.Keys) {
        Set-ItemProperty -Path $key -Name $name -Value $settings[$name] -Type String
    }
    # Only an administrator may read the secret
    $acl = Get-Acl $key
    $acl.SetAccessRuleProtection($true, $false)
    # SIDs of Administrators and SYSTEM: their names are translated on a non-English Windows
    foreach ($sid in @("S-1-5-32-544", "S-1-5-18")) {
        $who = New-Object Security.Principal.SecurityIdentifier($sid)
        $rule = New-Object Security.AccessControl.RegistryAccessRule($who, "FullControl", "ContainerInherit", "None", "Allow")
        $acl.AddAccessRule($rule)
    }
    Set-Acl -Path $key -AclObject $acl
}

Restart-Service -Name glpi-agent

# A first inventory now proves the link, and tells why when it fails
# Windows PowerShell 5.1 turns each stderr line into an error that "Stop" makes fatal
$log = & { $ErrorActionPreference = "Continue"; & $agent --force --logger=stderr 2>&1 | Out-String }
if ($log -match "New inventory") {
    if ($Update) { Write-Host "GLPI Agent updated from $current to $Version" }
    else { Write-Host "GLPI Agent $Version is linked to $Server" }
    return
}
Write-Host $log
# The HTTP status with its reason: a bare number may be a size or an ID in the log
if ($log -match "401 Unauthorized|Authorization header required|Wrong login or password") { throw "GLPI refused the credentials: the key was removed or its secret regenerated" }
if ($log -match "certificate verify failed") { throw "the GLPI certificate changed: run the new command of the Enrollment page" }
if ($log -match "403 Forbidden|Inventory is disabled") { throw "the inventory is disabled in GLPI" }
throw "the first inventory failed"
