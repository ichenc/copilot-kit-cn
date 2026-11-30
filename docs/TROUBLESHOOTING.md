# 故障排查

## 1. 打开 Copilot 还是英文

按顺序检查：

**① 守护任务是否在跑**
```powershell
Get-ScheduledTask -TaskName CopilotKitWatchdog | Select-Object TaskName,State
```
应为 `Running`。不是的话手动启动：`Start-ScheduledTask -TaskName CopilotKitWatchdog`。

**② 注入状态**
```powershell
& "$env:APPDATA\copilot-kit\tool\cpkit.exe" doctor
```
期望看到 `OK (current)` / `locale=zh-CN` / `stats={"writes":N}`。

**③ 看启动日志**
```powershell
Get-Content "$env:APPDATA\copilot-kit\launch.log" -Tail 20
```
正常应包含 `CDP port detected`、`injected once: 1/1 pages`、`resident injector started`。

**④ 确认用的是改造后的快捷方式**
右键桌面/开始菜单的 Copilot 图标 → 属性，目标应类似：
```
C:\Windows\System32\wscript.exe  "...\copilot-kit\launch-copilot-kit.vbs"
```
如果是直接指向 `github.exe`，说明快捷方式没改成功，重跑 `install.ps1`。

## 2. `doctor` 报 `no live CDP` / 端口连不上

多半是 WebView2 版本较新，注册表策略没生效：

```powershell
# 确认策略存在（管理员）
Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments' | Select-Object 'github.exe'
Get-ItemProperty 'HKCU:\Software\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments' | Select-Object 'github.exe'
```

值应为 `--remote-debugging-port=0 --remote-allow-origins=*`。没有就用管理员权限重跑 `install.ps1`。

再确认端口文件存在（Copilot 运行时）：
```powershell
Get-Content "$env:LOCALAPPDATA\com.github.githubapp\EBWebView\DevToolsActivePort"
```
第一行应是数字端口。

## 3. 托盘菜单还是英文

这是**预期行为**，不是故障。托盘右键菜单是原生 Windows 菜单，WebView2 注入覆盖不到，工具和本方案都无法汉化它。

## 4. 少数界面文字仍是英文

Copilot 更新后会出现上游词典未收录的新字符串，工具会安全回退成英文。可以到 [copilot-kit 仓库](https://github.com/chentaoxing/Copilot-kit/issues) 反馈词条，等上游更新词典。

## 5. AI 还是用英文回复

确认 `~/.copilot/AGENTS.md` 存在且包含语言指令。注意：
- 该文件只在**不存在时**由安装脚本写入（避免覆盖你的自定义指令）
- 如果已存在，手动在文件末尾加上：
  ```
  Always respond in Simplified Chinese.
  ```

## 6. 想完全还原

运行 `uninstall.ps1`（管理员），然后重启 Copilot。它会删除守护任务、恢复快捷方式、移除注册表策略、删除工具文件。

## 7. 快捷方式被 Copilot 更新覆盖

Copilot 自我更新可能重置快捷方式。重跑 `install.ps1` 即可；守护任务仍在，即使快捷方式被重置，直接从任意入口打开也会自动注入中文。
