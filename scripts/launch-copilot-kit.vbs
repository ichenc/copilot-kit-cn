' copilot-kit-cn launcher - starts GitHub Copilot with zh-CN overlay, no console window
' Copy to %APPDATA%\copilot-kit\launch-copilot-kit.vbs (install.ps1 does this automatically)
Set sh = CreateObject("WScript.Shell")
appdata = sh.ExpandEnvironmentStrings("%APPDATA%")
ps1 = appdata & "\copilot-kit\start-zh.ps1"
sh.Run """powershell.exe"" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & ps1 & """", 0, False
