# 原理与踩坑记录

## 背景

GitHub Copilot 桌面应用（Windows 原生版）目前没有官方中文界面开关：

- 官方功能请求 [github/copilot-cli#4407](https://github.com/github/copilot-cli/issues/4407) 自 2026-08 开放至今仍是 `open`，官方零回应
- 官方文档只列系统支持，没有语言选项

第三方开源项目 [chentaoxing/Copilot-kit](https://github.com/chentaoxing/Copilot-kit)（MIT，Rust 编写）通过 **WebView2 / CDP 运行时注入** 实现中文覆盖层：不修改 `github.exe` 本体，应用更新不受影响，`cpkit uninstall` 可完全还原。

## 注入链路

```
快捷方式/任意入口
   │
   ├─(经改造的 vbs)─► start-zh.ps1
   │                     │
   │                     ├─ 1. 关闭旧进程，启动 github.exe
   │                     ├─ 2. 注册表策略让 WebView2 带 --remote-debugging-port=0 启动
   │                     ├─ 3. 从 DevToolsActivePort 文件读取系统分配的真实端口
   │                     ├─ 4. cpkit config --port=<真实端口>
   │                     ├─ 5. cpkit __once 注入（重试直到命中页面）
   │                     └─ 6. 后台常驻 cpkit __inject，保持注入有效
   │
   └─ watchdog.ps1（开机自启，每 5 秒）
                          └─ Copilot 在运行但 doctor 不是 OK(current) → 自动 __once 注入
```

## 关键修复：新版 WebView2 的调试端口封锁

这是本项目相对上游 copilot-kit 的核心增量。

**现象**：上游工具用 `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` 环境变量给 WebView2 加 `--remote-debugging-port=<固定端口>`。在 WebView2 158（Chromium 136+）上，这个参数被静默丢弃——注入器连不上 CDP 端口，汉化完全失效。

**根因**（实测确认）：

1. Chromium 136+ 出于安全，禁止在**默认 user-data-dir** 下启用远程调试端口
2. 应用把 `--user-data-dir` 硬编码为 `com.github.githubapp\EBWebView`，通过环境变量传入的 `--user-data-dir` 会被覆盖
3. 实测对照：环境变量里的 `remote-debugging-port`、`remote-allow-origins`、`window-size` **全部被丢弃**，只有 `WEBVIEW2_USER_DATA_FOLDER` 能改变数据目录

**解法**：改用 WebView2 的**注册表策略**（优先级高于应用的运行时配置），针对 `github.exe` 单独放行：

| 项 | 值 |
|---|---|
| 路径 | `HKLM\SOFTWARE\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments`（HKCU 同路径亦生效） |
| 值名 | `github.exe` |
| 值 | `--remote-debugging-port=0 --remote-allow-origins=*` |

`--remote-debugging-port=0` 让系统自动分配空闲端口，写入 `DevToolsActivePort` 文件；脚本读取该文件的第一行即为真实端口，再喂给 `cpkit config --port`。这样既绕过了固定端口冲突，也避免硬编码。

## 实测验证数据

在 WebView2 158 / Copilot 1.5.0 环境：

```
cpkit doctor:
  http://tauri.localhost/chats/... -> OK (current)
  locale=zh-CN
  stats={"writes":51}
cdp responding: yes
dictionary: zh-CN (471 entries)
```

（`writes` 是实际替换的界面文字处数，因页面不同而浮动。）

## 已知限制

- **托盘右键菜单**：原生 Windows 菜单，不走 WebView2，DLL 注入覆盖不到
- **专有名词**：产品名、模型名等保留英文（上游词典设计）
- **更新后漏翻译**：Copilot 更新后个别新词条可能没有中文，会安全回退成英文
- **安全模型**：调试端口仅绑定 `127.0.0.1`，但同机其他进程理论上能连接 CDP。介意者请用卸载脚本移除策略

## 为什么不直接改 `github.exe`

- 违反应用完整性，更新即失效
- 可能触发安全软件告警
- 上游工具的设计优势就是"不碰本体、可完全还原"，本项目沿用这一思路
