# copilot-kit-cn

让 **GitHub Copilot 桌面应用**（Windows 原生版）显示简体中文界面。

> 官方目前没有中文界面开关（[功能请求 issue #4407](https://github.com/github/copilot-cli/issues/4407) 仍开放、官方未回应）。本项目基于开源项目 [chentaoxing/Copilot-kit](https://github.com/chentaoxing/Copilot-kit)，并修复了它在 **新版 WebView2（Chromium 136+）** 上调试端口被剥离、导致注入失效的问题。

![license](https://img.shields.io/badge/license-MIT-blue.svg) ![platform](https://img.shields.io/badge/platform-Windows%2010%2F11-blue.svg) ![shell](https://img.shields.io/badge/PowerShell-5.1%2B-green.svg)

---

## 效果

- 主界面、设置页、菜单、对话框等约 **471 条**字符串替换为简体中文
- 从任意入口打开 Copilot 都会自动汉化（桌面图标 / 开始菜单 / 任务栏 / 直接运行 exe）
- 另外写入全局指令，让 AI 用简体中文回复

**不会汉化的部分**：系统托盘右键菜单（原生 Windows 菜单）、产品名/模型名等专有名词（上游工具的设计）。

---

## 一键安装

用 **管理员权限** 打开 PowerShell（Win+X → 终端(管理员)），粘贴：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/ichenc/copilot-kit-cn/main/install.ps1 | iex"
```

或者下载后运行：

```powershell
curl -sLO https://raw.githubusercontent.com/ichenc/copilot-kit-cn/main/install.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

安装脚本会自动完成：
1. 探测 Copilot 安装位置
2. 下载 copilot-kit 到 `%APPDATA%\copilot-kit\tool`
3. 写入 WebView2 调试策略（HKCU 必需；管理员额外写 HKLM）
4. 修改快捷方式指向汉化启动器
5. 设置语言为 `zh-CN`
6. 注册开机自启守护任务 `CopilotKitWatchdog`
7. 写入 `~/.copilot/AGENTS.md`（仅当文件不存在时）

装完后**重启 Copilot** 即可看到中文。

---

## 手动安装

1. 从 [Releases](https://github.com/chentaoxing/Copilot-kit/releases) 下载 `copilot-kit-win-x64.zip`，把 `bin/cpkit.exe` 放到 `%APPDATA%\copilot-kit\tool\`
2. 用管理员权限写入注册表策略（见下方"原理"）
3. 把本仓库 `scripts/` 下三个文件复制到 `%APPDATA%\copilot-kit\`
4. 依次运行：
   ```powershell
   cd "$env:APPDATA\copilot-kit\tool"
   .\cpkit.exe install
   .\cpkit.exe locales zh-CN
   ```
5. 用本仓库的 `scripts/launch-copilot-kit.vbs` 覆盖 `%APPDATA%\copilot-kit\launch-copilot-kit.vbs`
6. 注册计划任务（见 `install.ps1`）

---

## 卸载

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/ichenc/copilot-kit-cn/main/uninstall.ps1 | iex"
```

或下载后运行 `uninstall.ps1`。它会：
- 删除守护任务 `CopilotKitWatchdog`
- 恢复原始快捷方式
- 删除注册表策略值
- 删除 `%APPDATA%\copilot-kit`（加 `-KeepTool` 可保留工具）
- 删除 `~/.copilot/AGENTS.md`（仅当内容与本工具写入的一致时）

卸载后重启 Copilot 恢复英文。

---

## 工作原理

```
快捷方式 / 任意入口
        │
        ▼
launch-copilot-kit.vbs  ──► start-zh.ps1
                                  │
                   1. 启动 github.exe
                   2. 注册表策略让 WebView2 开 --remote-debugging-port=0
                   3. 读取 DevToolsActivePort 拿到真实端口
                   4. cpkit config --port=<真实端口>
                   5. cpkit __once 注入中文覆盖层（重试到命中）
                   6. 后台挂 cpkit __inject 常驻
        │
        ▼
watchdog.ps1（开机自启，每 5 秒）
   ── 发现 Copilot 运行但没汉化 → 自动注入
```

**关键修复**：新版 WebView2（Chromium 136+）出于安全，会丢弃 `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` 里的 `--remote-debugging-port`，且应用硬编码的 user-data-dir 无法用 `--user-data-dir` 覆盖。解法是通过**注册表策略** `HKLM/HKCU\SOFTWARE\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments` 给 `github.exe` 单独放行调试端口，端口设为 `0`（系统自动分配），脚本再从 `DevToolsActivePort` 文件读取真实端口。详见 [docs/PRINCIPLE.md](docs/PRINCIPLE.md)。

---

## 文件说明

| 文件 | 作用 |
|---|---|
| `install.ps1` | 一键安装（管理员运行） |
| `uninstall.ps1` | 一键卸载 |
| `scripts/start-zh.ps1` | 启动 Copilot 并完成注入 |
| `scripts/watchdog.ps1` | 守护进程，保证任何入口打开都汉化 |
| `scripts/launch-copilot-kit.vbs` | 无黑框启动器（供快捷方式调用） |
| `docs/PRINCIPLE.md` | 原理与踩坑记录 |
| `docs/TROUBLESHOOTING.md` | 故障排查 |

---

## 验证是否生效

打开 Copilot 后运行：

```powershell
& "$env:APPDATA\copilot-kit\tool\cpkit.exe" doctor
```

看到 `OK (current)`、`locale=zh-CN`、`stats={"writes":N}` 即表示中文覆盖层已加载并替换了 N 处文字。

---

## 已知限制

- 系统托盘右键菜单是原生 Windows 菜单，无法注入汉化
- 产品名、模型名等专有名词保留英文
- Copilot 更新后个别词条可能漏翻译（会安全回退成英文）
- 调试端口只对 `127.0.0.1` 开放，同机其他进程理论上可连接（上游工具的安全模型）

---

## 风险提示

本项目使用的底层工具 `copilot-kit` 是第三方开源项目（MIT），与 GitHub / Microsoft 无关联。注册表策略会全局影响 WebView2 对 `github.exe` 的启动参数；如不放心，请用 `uninstall.ps1` 还原。

---

## 致谢与许可

- 核心汉化工具：[chentaoxing/Copilot-kit](https://github.com/chentaoxing/Copilot-kit)（MIT）
- 本项目脚本与文档：MIT，见 [LICENSE](LICENSE)
- 官方中文功能请求：[github/copilot-cli#4407](https://github.com/github/copilot-cli/issues/4407)
