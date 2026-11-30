# GitHub Copilot desktop app - Simplified Chinese overlay launcher
# Copy to %APPDATA%\copilot-kit\start-zh.ps1 (install.ps1 does this automatically)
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
