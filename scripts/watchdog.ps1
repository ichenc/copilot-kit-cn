# copilot-kit-cn watchdog - keeps the zh-CN overlay attached to GitHub Copilot.
# Copy to %APPDATA%\copilot-kit\watchdog.ps1 (install.ps1 does this automatically)
# Runs at logon, checks every 5s; injects whenever Copilot is up but not localized.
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
