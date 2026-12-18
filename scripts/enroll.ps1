#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Install GLPI Agent on Windows and link it to the ns8-glpi module. The Agents page of the module
# shows the command to run, with the tag of its own release in the URL:
#
#   & { $env:GLPI_AGENT_SECRET='<secret>'; try { & ([scriptblock]::Create((irm https://raw.githubusercontent.com/stephdl/ns8-glpi/<tag>/scripts/enroll.ps1))) -Server <url> -ClientId <id> -Tag <tag> -Fingerprint <sha256$...> } finally { Remove-Item Env:GLPI_AGENT_SECRET -ErrorAction SilentlyContinue } }
#
# Run it in PowerShell as administrator. With -User instead of -ClientId, the secret is the basic
# authentication password. The secret comes from the environment, so it does not show in the
# process list. Running it again only updates the configuration: use it after a secret
# regeneration.

param(
    [Parameter(Mandatory)][string]$Server,
    [string]$ClientId = "",
    [string]$User = "",
    [string]$Tag = "",
    [string]$Fingerprint = "",
    [string]$HttpdTrust = "",
    [switch]$Deploy,
    # renovate: datasource=github-releases packageName=glpi-project/glpi-agent
    [string]$Version = "1.21"
)

$ErrorActionPreference = "Stop"

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "run PowerShell as administrator"
}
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
$agent = "$agentDir\perl\bin\glpi-agent.exe"
$installed = Test-Path $agent
# 7z comes with the deploy feature only
$missingDeploy = $Deploy -and -not (Test-Path "$agentDir\perl\bin\7z.exe")

if (-not $installed -or $missingDeploy) {
    $msi = Join-Path $env:TEMP "GLPI-Agent-$Version-x64.msi"
    Invoke-WebRequest -UseBasicParsing -OutFile $msi `
        -Uri "https://github.com/glpi-project/glpi-agent/releases/download/$Version/GLPI-Agent-$Version-x64.msi"
    # Start-Process joins an argument array without quotes: one string keeps paths with spaces whole
    $arguments = "/i `"$msi`" /quiet /norestart"
    # Deploy and collect tasks are not installed by default since agent 1.8
    if ($Deploy) { $arguments += " ADDLOCAL=feat_DEPLOY,feat_COLLECT" }
    $process = Start-Process msiexec.exe -Wait -PassThru -ArgumentList $arguments
    Remove-Item $msi -ErrorAction SilentlyContinue
    # 3010: installed, a restart is needed to finish
    if ($process.ExitCode -ne 0 -and $process.ExitCode -ne 3010) {
        throw "the GLPI Agent installer failed with exit code $($process.ExitCode)"
    }
}

$key = "HKLM:\SOFTWARE\GLPI-Agent"
if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
foreach ($name in $settings.Keys) {
    Set-ItemProperty -Path $key -Name $name -Value $settings[$name] -Type String
}
# Only an administrator may read the secret
$acl = Get-Acl $key
$acl.SetAccessRuleProtection($true, $false)
foreach ($who in @("BUILTIN\Administrators", "NT AUTHORITY\SYSTEM")) {
    $rule = New-Object Security.AccessControl.RegistryAccessRule($who, "FullControl", "ContainerInherit", "None", "Allow")
    $acl.AddAccessRule($rule)
}
Set-Acl -Path $key -AclObject $acl

Restart-Service -Name glpi-agent

# A first inventory now proves the link, and tells why when it fails
$log = & $agent --force --logger=stderr 2>&1 | Out-String
if ($log -match "New inventory") {
    Write-Host "GLPI Agent $Version is linked to $Server"
    return
}
Write-Host $log
# The HTTP status with its reason: a bare number may be a size or an ID in the log
if ($log -match "401 Unauthorized|Authorization header required|Wrong login or password") { throw "GLPI refused the credentials: the key was removed or its secret regenerated" }
if ($log -match "certificate verify failed") { throw "the GLPI certificate changed: run the new command of the Agents page" }
if ($log -match "403 Forbidden|Inventory is disabled") { throw "the inventory is disabled in GLPI" }
throw "the first inventory failed"
