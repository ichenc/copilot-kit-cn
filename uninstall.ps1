#Requires -Version 5.1
<#
.SYNOPSIS
  copilot-kit-cn - uninstaller. Restores GitHub Copilot to its original English UI.
#>
[CmdletBinding()]
param(
    [switch]$KeepTool,
    [switch]$KeepInstructions
)

$ErrorActionPreference = 'Continue'

function Write-Step { param([string]$m) Write-Host "[*] $m" -ForegroundColor Cyan }
function Write-Ok   { param([string]$m) Write-Host "[+] $m" -ForegroundColor Green }
function Write-Warn2 { param([string]$m) Write-Host "[!] $m" -ForegroundColor Yellow }

$kitRoot = Join-Path $env:APPDATA 'copilot-kit'
$toolDir = Join-Path $kitRoot 'tool'
$cpkit = Join-Path $toolDir 'cpkit.exe'

# ---------- 1. remove watchdog task ----------
Write-Step 'Removing watchdog task ...'
Unregister-ScheduledTask -TaskName 'CopilotKitWatchdog' -Confirm:$false -ErrorAction SilentlyContinue
Write-Ok 'Watchdog task removed'

# ---------- 2. stop processes ----------
Write-Step 'Stopping Copilot and injector ...'
Get-Process github, cpkit -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 800

# ---------- 3. restore shortcuts via cpkit ----------
if (Test-Path $cpkit) {
    Write-Step 'Restoring original shortcuts ...'
    Push-Location $toolDir
    try { & $cpkit uninstall 2>&1 | Out-Null } finally { Pop-Location }
    Write-Ok 'Shortcuts restored'
}

# ---------- 4. remove registry policy ----------
Write-Step 'Removing WebView2 policy values ...'
foreach ($key in @(
    'HKCU:\Software\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments',
    'HKLM:\SOFTWARE\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments'
)) {
    Remove-ItemProperty -Path $key -Name 'github.exe' -ErrorAction SilentlyContinue
}
Write-Ok 'Registry policy values removed'

# ---------- 5. remove global instructions (only if written by us) ----------
if (-not $KeepInstructions) {
    $agentsPath = Join-Path $env:USERPROFILE '.copilot\AGENTS.md'
    if (Test-Path $agentsPath) {
        $content = Get-Content $agentsPath -Raw
        # "always use" in Simplified Chinese, built from code points so this file stays ASCII-only
        $zhPhrase = [string]([char]0x59CB + [char]0x7EC8 + [char]0x4F7F + [char]0x7528)
        if ($content -match 'Always respond in Simplified Chinese' -or $content -match $zhPhrase) {
            Remove-Item $agentsPath -Force
            Write-Ok "Global instructions removed: $agentsPath"
        } else {
            Write-Warn2 "AGENTS.md was not created by this tool, left untouched: $agentsPath"
        }
    }
}

# ---------- 6. remove tool files ----------
if (-not $KeepTool) {
    if (Test-Path $kitRoot) {
        Write-Step "Removing $kitRoot ..."
        Remove-Item -Recurse -Force $kitRoot -ErrorAction SilentlyContinue
        Write-Ok 'Tool files removed'
    }
} else {
    Write-Warn2 "Tool files kept at: $kitRoot"
}

Write-Host ''
Write-Ok 'DONE. Restart GitHub Copilot - the UI should be back to English.'
