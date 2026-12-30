# 使用说明

界面是英文的，下面直接用界面上的名称。

- [权限](#权限)
- [使用](#使用)
- [设置](#设置)
- [URL 命令](#url-命令)
- [从 HyperSwitch NG 1.x 升级](#从-hyperswitch-ng-1x-升级)

## 权限

首次运行时要手动授权，应用会自动打开引导窗口。

| 权限 | 是否必需 | 用途 |
| --- | --- | --- |
| 辅助功能（Accessibility） | 必需 | 拦截 `⌘Tab`、激活并提升选中的窗口 |
| 屏幕录制（Screen Recording） | 必需（缩略图） | 通过 ScreenCaptureKit 抓取窗口预览；拒绝后仍可切换，但只显示应用图标占位 |
| 输入监控（Input Monitoring） | 可选 | 部分系统上作为事件 tap 的补充授权 |

授权步骤：

1. 启动 `dist/NeoHyperSwitch.app`。未完成引导或缺少权限时，应用会自动打开 Setup；也可以从菜单栏 **Permissions → Setup…**，或打开 `neohyperswitch://setup`。
2. 在 Setup 窗口点击 **Accessibility** 对应的 **Open Settings…**，在“系统设置 → 隐私与安全性 → 辅助功能”中打开 NeoHyperSwitch。macOS 可能要求 Touch ID 或登录密码确认，这是系统权限修改的正常步骤。
3. 点击 **Screen Recording** 对应的 **Open Settings…**，在“系统设置 → 隐私与安全性 → 屏幕录制”中打开 NeoHyperSwitch。系统可能要求退出并重新打开应用。
4. Input Monitoring 通常不必开启；只有在确认事件 tap 无法工作时，再到“隐私与安全性 → 输入监控”中授权。
5. 回到 Setup 窗口点击 **Recheck**。如果状态仍不正确，点击 **Relaunch NeoHyperSwitch**，或手动退出后重新打开。

如果应用已经出现在列表中但开关是打开的，仍然没有权限，通常是签名身份变化后 TCC 记录对不上。先把应用从列表中移除（`−`），再重新添加。

更新后不用重新授权，原因见[开发说明](DEVELOPMENT.md#签名与权限)。

## 使用

- 快速点一下 `⌘Tab`：直接切到上一个窗口，面板不会闪一下。这是通过 pending 阶段实现的：窗口列表和布局已经准备好，但按住 `⌘` 的时间没到 `Show switcher after`（默认 120ms）就不绘制。
- 按住 `⌘` 超过显示延迟：切换条出现，之后反复按 `Tab` 在窗口间移动；松开 `⌘` 激活当前选中的窗口。
- 延迟期间继续按 `Tab` 或 `⌘` + 反引号键会静默继续循环；按 `←` / `→`、输入字符、`Backspace` 会立即显示面板；`Esc` 取消，`Return` 提交。
- `Shift+⌘Tab` 从反方向打开，默认选中最后一个窗口。面板打开后，单独按一下 `Shift` 后退一个窗口；按住 `Shift` 会自动重复后退。
- `←` / `→` 逐个移动，`↑` / `↓` 按行移动，`Tab` 前后移动，`Return` 确认，`Esc` 取消。
- 输入文字会静默跳到第一个匹配窗口，`Backspace` 删除搜索缓冲区字符；没有可见搜索框或过滤列表。
- 鼠标悬停会改变选中项（面板可见后），滚轮切换选择，点击卡片立即切换；点击条外区域取消。条外背景不压暗，面板仍是全屏透明点击层。
- 面板位于鼠标所在屏幕，横条水平居中并略高于屏幕中心（约 49–50%）。切换器打开期间，其他 `⌘` 组合键会被吞掉，不会发送到后台应用。
- Preferences / Setup 会在当前 Space 打开并置于最前。应用已经在运行时再次打开它（Finder、Spotlight、Launchpad、`open -a NeoHyperSwitch`）会显示 Preferences；菜单栏图标和 Dock 图标都隐藏时，这就是回到设置的入口。

菜单栏菜单还提供：Show Switcher、Preferences…、Window Filters…、Permissions 子菜单（Accessibility / Screen Recording / Input Monitoring 状态、Setup…、Recheck）、Launch at Login、Reset Window Order、About NeoHyperSwitch、Quit NeoHyperSwitch。

## 设置

菜单栏 **Preferences…** 打开工具栏式设置窗口（`NSTabViewController`，`.toolbar`）。窗口会随当前页面调整大小，没有空白区域，也没有 Done 按钮。页面切换或窗口重新获得焦点时会重新读取当前值。

| 页面 | 设置 | 默认值 | 说明 |
| --- | --- | --- | --- |
| General | Launch NeoHyperSwitch at login | 关闭 | 通过 `SMAppService` 注册登录项；从构建目录运行可能注册失败，建议安装到 `/Applications` |
| General | All windows: [修饰键] + Tab | 开启，⌘ Command | 控制全局窗口切换快捷键；关闭复选框可完全交还系统 |
| General | Current app’s windows: [修饰键] + 反引号键 | 开启，⌘ Command | `⌘` + 反引号键只显示当前应用窗口；键固定为 Tab 上方那个键，修饰键可选 |
| General | Show switcher after | 120 ms | 0–1000 ms；低于这个时间的快速 `⌘Tab` 直接切窗口，不显示面板 |
| General | Show on | Active Screen | Active Screen / Main Screen |
| General | Press Shift to cycle backwards | 开启 | 开启后单独按/按住 Shift 后退；关闭后 Shift 不参与反向切换 |
| General | Show icon in menu bar | 开启 | 隐藏后可用重新打开应用的方式回到 Preferences |
| General | Show icon in Dock | 关闭 | 可选显示 Dock 图标 |
| Windows | List windows by | Most recent window | Most recent window：每个窗口单独按最近使用排序；App (grouped)：同一应用的窗口排在一起。快速 `⌘Tab` 都回到上一个使用的窗口 |
| Windows | Include windows from other Spaces and minimized windows | 关闭 | 对应旧版“离屏窗口”；默认只列当前 Space 的可见窗口 |
| Windows | Include windows from other displays | 关闭 | 多显示器时只列当前屏幕窗口 |
| Windows | Include all windows that Mission Control shows | 开启 | 额外列出浮层/模态对话框、后台代理窗口和本应用自己的设置/引导窗口 |
| Windows | Excluded apps | 空 | 用 `+` 选择应用，或直接编辑 bundle ID；窗口不会进入切换器 |
| Appearance | Thumbnail size | 176 pt | 120–240 pt，实时影响预览宽度 |
| Appearance | Quality | Medium | Low (faster) / Medium / High (sharpest)，对应最大 320 / 480 / 720 像素宽 |
| Appearance | Theme | System Default | System Default / Dark / Light |
| Appearance | Hide animation | None | None / Fade |
| Appearance | App icon on previews | Medium | 缩略图中央的应用图标：None（不显示）/ Small / Medium / Large |
| Appearance | Show large app icons while previews load | 关闭 | 放大无缩略图时的应用图标占位 |
| Permissions | Accessibility / Screen Recording / Input Monitoring | — | 显示状态，提供 **Open Settings…** 和 **Recheck** |
| About | 版本、GitHub、Report an Issue、Restore Defaults… | — | 显示版本 2.0.0 (build 200)；不包含 Sparkle 自动更新和匿名统计 |

菜单栏 **Window Filters…** 和 `neohyperswitch://filters` 会直接打开 Preferences 的 Windows 页。

设置保存在 `UserDefaults`（bundle ID `io.github.kumiko42.neohyperswitch`）。如需恢复默认值，可在 About 页点 **Restore Defaults…**（会重置快捷键、窗口次序与过滤、外观；macOS 权限和登录项保持不变），或退出应用后执行：

```bash
defaults delete io.github.kumiko42.neohyperswitch
```

旧版还有若干依赖旧架构或 Sparkle 的项（后台自动更新、匿名统计、完整 App Switcher 模式等）；本版本没有伪装实现，不支持的控件不再出现在界面里。

## URL 命令

应用注册了 `neohyperswitch` scheme；旧版 `hyperswitch-ng` 仍然接受，便于升级后的脚本继续使用：

```bash
open "neohyperswitch://show"        # 打开切换器（松开 ⌘ 不会提交）
open "neohyperswitch://hide"        # 关闭切换器
open "neohyperswitch://snapshot"    # 将当前面板截图写到日志目录
open "neohyperswitch://preferences" # 打开设置
open "neohyperswitch://filters"     # 打开窗口筛选
open "neohyperswitch://setup"       # 打开权限引导
```

URL 由 `AppDelegate` 的 URL 处理入口响应，两个 scheme 都在 `Resources/Info.plist` 中声明。

## 从 HyperSwitch NG 1.x 升级

2.0.0 改了应用名、target、bundle ID 和签名身份，旧版 1.x 的授权不能直接沿用：

1. 退出旧版 HyperSwitch NG；确认菜单栏里没有两个切换器同时运行。
2. 删除旧的 `HyperSwitch.app`（或至少移出“应用程序”目录），再安装 `dist/NeoHyperSwitch.app` / `/Applications/NeoHyperSwitch.app`。
3. 按上一节重新授予一次辅助功能和屏幕录制权限；这是因为 bundle ID 和签名都变了，属于预期行为。
4. 旧版 `com.hyperswitch.ng` 域的偏好会在首次启动时导入一次（快捷键、主题、缩略图、窗口过滤、排除列表、应用顺序等），旧域本身不会被删除。
5. 旧 URL scheme `hyperswitch-ng://` 仍然接受；新 scheme 是 `neohyperswitch://`。日志目录改为 `~/Library/Logs/NeoHyperSwitch/`。
6. GitHub 仓库现在是 `kumiko42/spk-mac-neohyperswitch`，旧地址会自动跳转。
