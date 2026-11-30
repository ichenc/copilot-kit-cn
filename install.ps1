#Requires -Version 5.1
<#
.SYNOPSIS
  copilot-kit-cn - one-click installer for GitHub Copilot desktop Simplified Chinese UI.
.DESCRIPTION
  Downloads copilot-kit, enables WebView2 CDP via registry policy, patches the
  shortcut, installs a watchdog scheduled task, and writes global AI instructions.
  Must be run from an elevated PowerShell (administrator) to write HKLM policy.
#>
[CmdletBinding()]
param(
    [string]$KitVersion = 'v0.6.0',
    [switch]$SkipGlobalInstructions
)

$ErrorActionPreference = 'Stop'
$VerbosePreference = 'SilentlyContinue'

function Write-Step { param([string]$m) Write-Host "[*] $m" -ForegroundColor Cyan }
function Write-Ok   { param([string]$m) Write-Host "[+] $m" -ForegroundColor Green }
function Write-Warn2 { param([string]$m) Write-Host "[!] $m" -ForegroundColor Yellow }
function Write-Fail { param([string]$m) Write-Host "[-] $m" -ForegroundColor Red }

# ---------- 0. admin check ----------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Warn2 'Not running as administrator. HKCU policy will still work; HKLM policy will be skipped.'
    Write-Warn2 'Right-click PowerShell -> Run as administrator and re-run for full effect.'
}

# ---------- 1. locate Copilot ----------
$exe = Join-Path $env:LOCALAPPDATA 'Programs\GitHub Copilot\github.exe'
if (-not (Test-Path $exe)) {
    $exe = Join-Path $env:ProgramFiles 'GitHub Copilot\github.exe'
}
if (-not (Test-Path $exe)) {
    Write-Fail 'GitHub Copilot desktop app not found. Install it first from https://github.com/github/copilot'
    exit 1
}
Write-Ok "Copilot found: $exe"

# ---------- 2. prepare dirs ----------
$kitRoot = Join-Path $env:APPDATA 'copilot-kit'
$toolDir = Join-Path $kitRoot 'tool'
New-Item -ItemType Directory -Force -Path $toolDir | Out-Null

# ---------- 3. download copilot-kit ----------
$cpkit = Join-Path $toolDir 'cpkit.exe'
if (-not (Test-Path $cpkit)) {
    $url = "https://github.com/chentaoxing/Copilot-kit/releases/download/$KitVersion/copilot-kit-win-x64.zip"
    $zip = Join-Path $env:TEMP 'copilot-kit-win-x64.zip'
    $extract = Join-Path $env:TEMP 'copilot-kit-extract'
    Write-Step "Downloading copilot-kit $KitVersion ..."
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
        if (Test-Path $extract) { Remove-Item -Recurse -Force $extract }
        Expand-Archive -Path $zip -DestinationPath $extract -Force
        $srcExe = Get-ChildItem -Path $extract -Filter 'cpkit.exe' -Recurse | Select-Object -First 1
        if (-not $srcExe) { throw 'cpkit.exe not found in archive' }
        Copy-Item $srcExe.FullName $cpkit -Force
        Remove-Item $zip -Force -ErrorAction SilentlyContinue
        Remove-Item -Recurse -Force $extract -ErrorAction SilentlyContinue
        Write-Ok "copilot-kit installed: $cpkit"
    } catch {
        Write-Fail "Download failed: $_"
        exit 1
    }
} else {
    Write-Ok "copilot-kit already present: $cpkit"
}

# ---------- 4. registry policy (WebView2 CDP) ----------
$argValue = '--remote-debugging-port=0 --remote-allow-origins=*'
$hkcu = 'HKCU:\Software\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments'
try {
    if (-not (Test-Path $hkcu)) { New-Item -Path $hkcu -Force | Out-Null }
    New-ItemProperty -Path $hkcu -Name 'github.exe' -Value $argValue -PropertyType String -Force | Out-Null
    Write-Ok 'HKCU WebView2 policy written'
} catch {
    Write-Fail "Failed to write HKCU policy: $_"
    exit 1
}
if ($isAdmin) {
    $hklm = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments'
    try {
        if (-not (Test-Path $hklm)) { New-Item -Path $hklm -Force | Out-Null }
        New-ItemProperty -Path $hklm -Name 'github.exe' -Value $argValue -PropertyType String -Force | Out-Null
        Write-Ok 'HKLM WebView2 policy written'
    } catch {
        Write-Warn2 "Failed to write HKLM policy: $_"
    }
}

# ---------- 5. generate helper scripts (ASCII-only for PS 5.1 -File) ----------
$startPs1 = @'
# GitHub Copilot desktop app - Simplified Chinese overlay launcher
# Registry policy opens CDP, copilot-kit injects the zh-CN overlay.
$ErrorActionPreference = 'SilentlyContinue'
$KitRoot = Join-Path $env:APPDATA 'copilot-kit'
$Bin = Join-Path $KitRoot 'tool'
$Log = Join-Path $KitRoot 'launch.log'
$Cp = Join-Path $env:LOCALAPPDATA 'com.github.githubapp\EBWebView\DevToolsActivePort'
$Exe = Join-Path $env:LOCALAPPDATA 'Programs\GitHub Copilot\github.exe'
if (-not (Test-Path $Exe)) { $Exe = Join-Path $env:ProgramFiles 'GitHub Copilot\github.exe' }

function W($msg) {
    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $msg"
    Add-Content -Path $Log -Value $line -Encoding UTF8
}
W "=== launch start ==="

Get-Process github, cpkit, msedgewebview2 -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 1500

Start-Process -FilePath $Exe
W "copilot launched"

$port = ''
for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Milliseconds 700
    if (Test-Path $Cp) {
        $lines = Get-Content $Cp
        if ($lines.Count -ge 1 -and $lines[0].Trim() -match '^\d+$') {
            $port = $lines[0].Trim()
            break
        }
    }
}
if (-not $port) {
    W "ERROR: no CDP port detected"
    W "=== launch end ==="
    exit
}
W "CDP port detected: $port"

& "$Bin\cpkit.exe" config --port=$port | Out-Null

for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Milliseconds 600
    $once = & "$Bin\cpkit.exe" __once 2>&1 | Out-String
    if ($once -match 'injected once') {
        W "__once: $($once.Trim())"
        if ($once -match 'injected once: [1-9]') { break }
    }
}
Start-Sleep -Seconds 2
$once2 = & "$Bin\cpkit.exe" __once 2>&1 | Out-String
W "__once(final): $($once2.Trim())"

Start-Process -FilePath "$Bin\cpkit.exe" -ArgumentList '__inject' -WindowStyle Hidden
W "resident injector started"
W "=== launch end ==="
'@

$watchPs1 = @'
# copilot-kit-cn watchdog - keeps the zh-CN overlay attached to GitHub Copilot.
# Runs at logon, checks every 5s; injects whenever Copilot is up but not localized.
# ASCII-only content for Windows PowerShell 5.1 -File compatibility.
$ErrorActionPreference = 'SilentlyContinue'
$Bin = Join-Path $env:APPDATA 'copilot-kit\tool'
$Cp = Join-Path $env:LOCALAPPDATA 'com.github.githubapp\EBWebView\DevToolsActivePort'

while ($true) {
    Start-Sleep -Seconds 5
    $g = Get-Process github -ErrorAction SilentlyContinue
    if (-not $g) { continue }

    $port = ''
    if (Test-Path $Cp) {
        $lines = Get-Content $Cp
        if ($lines.Count -ge 1 -and $lines[0].Trim() -match '^\d+$') {
            $port = $lines[0].Trim()
        }
    }
    if (-not $port) { continue }

    & "$Bin\cpkit.exe" config --port=$port | Out-Null
    $doc = & "$Bin\cpkit.exe" doctor 2>&1 | Out-String
    if ($doc -notmatch 'OK \(current\)') {
        & "$Bin\cpkit.exe" __once 2>&1 | Out-Null
    }
}
'@

$vbs = @'
' copilot-kit-cn launcher - starts GitHub Copilot with zh-CN overlay, no console window
Set sh = CreateObject("WScript.Shell")
appdata = sh.ExpandEnvironmentStrings("%APPDATA%")
ps1 = appdata & "\copilot-kit\start-zh.ps1"
sh.Run """powershell.exe"" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & ps1 & """", 0, False
'@

$enc = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path $kitRoot 'start-zh.ps1'), $startPs1, $enc)
[System.IO.File]::WriteAllText((Join-Path $kitRoot 'watchdog.ps1'), $watchPs1, $enc)
[System.IO.File]::WriteAllText((Join-Path $kitRoot 'launch-copilot-kit.vbs'), $vbs, [System.Text.Encoding]::ASCII)
Write-Ok 'Helper scripts generated'

# ---------- 6. configure copilot-kit + shortcut ----------
Push-Location $toolDir
try {
    & $cpkit install 2>&1 | Out-Null
    & $cpkit locales zh-CN 2>&1 | Out-Null
    Write-Ok 'Shortcut patched; locale set to zh-CN'
} finally {
    Pop-Location
}
# Overwrite the vbs that cpkit install regenerated with our launcher
[System.IO.File]::WriteAllText((Join-Path $kitRoot 'launch-copilot-kit.vbs'), $vbs, [System.Text.Encoding]::ASCII)

# ---------- 7. watchdog scheduled task ----------
$taskName = 'CopilotKitWatchdog'
$watchdog = Join-Path $kitRoot 'watchdog.ps1'
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$watchdog`""
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -Hidden -ExecutionTimeLimit (New-TimeSpan -Days 3650)
$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited
Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Force | Out-Null
Start-ScheduledTask -TaskName $taskName
Write-Ok 'Watchdog task registered and started'

# ---------- 8. global AI instructions ----------
if (-not $SkipGlobalInstructions) {
    $agentsPath = Join-Path $env:USERPROFILE '.copilot\AGENTS.md'
    if (-not (Test-Path $agentsPath)) {
        New-Item -ItemType Directory -Force -Path (Split-Path $agentsPath) | Out-Null
        $agents = @'
# Global Instructions

## Language

- Always respond in Simplified Chinese, including explanations, summaries, plans and error messages.
- Write comments, docs and commit messages in Simplified Chinese.
- Keep technical identifiers (variable/function/API/CLI names) in English.
'@
        [System.IO.File]::WriteAllText($agentsPath, $agents, $enc)
        Write-Ok "Global instructions written: $agentsPath"
    } else {
        Write-Warn2 "AGENTS.md already exists, left untouched: $agentsPath"
    }
}

Write-Host ''
Write-Ok 'DONE. Close and reopen GitHub Copilot from any shortcut - the UI should now be Simplified Chinese.'
Write-Host '  Check with:' -ForegroundColor Gray
Write-Host "    & `"$env:APPDATA\copilot-kit\tool\cpkit.exe`" doctor" -ForegroundColor Gray
