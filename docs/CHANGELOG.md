# 更新日志

本项目遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/) 的结构，版本号使用语义化版本。

## [Unreleased]

### 新增

- 界面支持简体中文、日文和英文，默认跟随系统，可在“通用”页随时切换，不用重启。
- “显示已最小化的窗口”成为单独的选项，默认关闭；以前和“其他桌面的窗口”共用一个开关，已经打开的会沿用。最小化的窗口排在最后，快速 `⌘Tab` 不会把它们弹回来。
- “隐藏透明的覆盖窗口”选项，默认关闭。这类窗口（例如 Cua Driver 盖在全屏上的一层）即使列出，也不再被当成正在使用的窗口。
- README 和使用说明有中、英、日三种语言。
- 自动构建：每次推送都会运行测试并打包，推送版本标签时发布到 GitHub Releases。下载版同时支持 Apple 芯片和 Intel。
- Windows 页新增 `List windows by`：`Most recent window`（默认，每个窗口单独按最近使用排序）或 `App (grouped)`（同一应用的窗口排在一起）。
- 单元测试（`make test`，覆盖窗口次序逻辑）和 `make switch-test`（真实切换几次并检查结果）；原 `make test` 的诊断改名为 `make self-test`，并报告当前窗口、快速 `⌘Tab` 的目标和枚举耗时。

### 变更

- 窗口次序改为记录每个**窗口**的焦点历史，不再只记录应用。来源是本应用自己的切换、`NSWorkspace` 激活通知，以及对前台应用的 Accessibility 焦点监听（后台队列，0.25 秒超时，不在打开路径上）。
- 菜单栏 `Reset Application Order` 改名为 `Reset Window Order`。
- 枚举窗口时缓存 `NSRunningApplication`，本机 14 个窗口的枚举中位数从约 2.1 ms 降到约 0.4 ms；缩略图准备推迟到面板布局时。
- 新的应用图标：两个叠放的窗口，黄、黑、白纯色，由 `Scripts/make-icon.swift` 绘制。
- README 精简为介绍和安装；使用说明、故障排查、开发说明和更新日志移到 `docs/`。`LICENSE` 改为标准 MIT 文本。
- 代码结构：`AppOrderTracker` 拆为 `Ordering/` 下的纯逻辑与系统接入两部分；`WindowEnumerator` 拆出 `WindowServer`、`WindowFilter`；AX 辅助函数集中到 `AXWindow`；屏幕选择移到 `ScreenLocator`。

### 修复

- 修复权限引导窗口里各行文字和按钮没有对齐、关于页的链接指向旧仓库地址的问题。
- 修复同一应用有多个窗口时，快速 `⌘Tab` 切到该应用的另一个窗口、而不是回到上一个应用的问题。两种排序方式下，快速 `⌘Tab` 都回到上一个使用的窗口。
- 修复前台应用没有可列出的窗口，或当前窗口在另一块屏幕上时，快速 `⌘Tab` 跳过最近使用的窗口的问题。
- 修复预览图上下或左右的黑边：预览框改为窗口自己的长宽比，不再垫黑色底板；缩略图未到时显示淡色占位，窄窗口的应用图标也不再被裁掉。
- 修复 `Restore Defaults…` 后应用顺序会被内存中的旧记录写回的问题。
- 合盖睡眠、开盖后切换器失效：真正原因是 Chrome、ChatGPT 等应用失焦后仍占着 Secure Event Input，macOS 在此期间不把按键交给任何事件 tap，`⌘Tab` 回落到系统切换器。新增 `SecureInputHotKeys`：每 0.25 秒检查 `IsSecureEventInputEnabled()`，开启时临时关闭系统 `⌘Tab` / `⌘⇧Tab` / `` ⌘` `` symbolic hotkey，并用 Carbon `RegisterEventHotKey` 注册切换快捷键；面板打开期间额外注册「修饰键 + Esc / Return / 方向键」。松开 `⌘` 仍由标志位轮询提交。Secure Input 释放、退出或收到 SIGTERM / SIGINT / SIGHUP 时恢复系统快捷键，启动时也会先恢复一次，防止上次崩溃留下关闭状态。日志会记录持有 Secure Input 的进程。

## [2.0.0] - 2026-11-06

### 新增

- 预览条自动换行：窗口多于一行能放下的数量时自动加行，直到屏幕高度放不下才按整行上下滚动（右侧有滚动指示）；`↑` / `↓` 按行移动。卡片视图复用，选中变化只重绘两张卡片。
- 缩略图中央应用图标可设置：Appearance → App icon on previews（None / Small / Medium / Large）。
- `⌘Tab` 会话增加 pending → visible 两阶段：窗口列表、选中项和面板布局在屏幕外准备好，按住 `⌘` 超过 `showDelayMS`（默认 120ms，可设 0–1000）才显示。快速点一下 `⌘Tab` 直接切到上一个窗口，面板完全不出现；延迟期间继续按 `Tab` / `⌘` + 反引号键静默循环，方向键、输入字符或 `Backspace` 立即显示面板。
- Windows 页新增 `Include all windows that Mission Control shows`（默认开启）：额外列出浮层（layer 3）、有标题或足够大的模态对话框（layer 8）、后台代理 / XPC 服务的可见窗口，以及 NeoHyperSwitch 自己的 Preferences / Setup 窗口；始终排除 Dock、控制中心、通知中心、WindowManager、SystemUIServer、壁纸代理、Spotlight、loginwindow 等系统 UI。所有模式下隐藏菜单栏应用离屏、无标题的辅助窗口。
- 设置窗口重建为工具栏式 `NSTabViewController`（`.toolbar`），随页面调整大小，没有空白区域和 Done 按钮；页面为 General / Windows / Appearance / Permissions / About，移除伪造和长期禁用控件。
- General 页新增 `Show switcher after` 延迟设置、菜单栏 / Dock 图标开关；Windows 页内置排除应用表格，可直接编辑 bundle ID；Permissions 页提供三项权限状态、`Open Settings…` 和 `Recheck`。
- 新的菜单栏模板图标（窗口卡片条），不再使用会被认成“屏幕镜像”的 SF Symbol；新的应用图标按 macOS 26/27 图标网格绘制，由 `Scripts/make-icon.swift` 生成。
- 本地稳定签名：`build.sh` 自动调用 `Scripts/setup-signing.sh`，创建一次自签名 `NeoHyperSwitch Local Signing` 身份（独立钥匙串，随机密码 mode 600），之后每次构建都用它签名，TCC 权限在更新后保留。支持 `SIGN_IDENTITY` 使用真实证书、`ADHOC=1` 强制 ad-hoc。
- 新增进程优先级管理：`NSAppSleepDisabled`、进程级 `.userInitiatedAllowingIdleSystemSleep` activity、切换器会话级 `.latencyCritical` activity；事件 tap 线程和激活队列使用 `.userInteractive`。
- 应用已在运行时再次打开（Finder、Spotlight、Launchpad、`open -a`）会显示 Preferences；Preferences / Setup 通过 `WindowPresenter` 在当前 Space 置前。
- `make install` / `./build.sh --install` 会退出正在运行的应用，用 `rsync --delete` 原地替换 `/Applications/NeoHyperSwitch.app` 并重新启动。
- `make test` 运行 `--self-test` 诊断并输出日志；`make icon` 重新生成应用图标。

### 变更

- GitHub 仓库从 `kumiko42/new-hyperswitch` 改名为 `kumiko42/NeoHyperSwitch`（旧地址自动重定向）。
- 应用、target 和产物改名为 **NeoHyperSwitch**：`dist/NeoHyperSwitch.app`，bundle ID `io.github.kumiko42.neohyperswitch`，版本 2.0.0；URL scheme 改为 `neohyperswitch://`，旧 `hyperswitch-ng://` 继续兼容；日志目录改为 `~/Library/Logs/NeoHyperSwitch/`。
- 首次启动从旧 `com.hyperswitch.ng` 域导入一次偏好（快捷键、主题、缩略图、窗口过滤、排除列表、应用顺序等），旧域保留不删除。
- 激活不再有松开 `⌘` 后的人为延迟。`WindowActivator` 优先调用 SkyLight 私有 API `_SLPSSetFrontProcessWithOptions`（带窗口 ID、`kCPSUserGenerated`）和两条 `SLPSPostEventRecordTo`，一次把目标窗口置前并设为 key；AX raise + main/focused 继续在同一 `.userInteractive` 串行队列执行，但不阻塞视觉切换。
- 为没有 SkyLight 符号的环境保留公开回退路径：`NSRunningApplication.activate(options: [])` + AX raise，不再使用 `.activateAllWindows`。
- 打开路径不再对每个记住的应用调用一次 `NSRunningApplication.runningApplications(withBundleIdentifier:)`；`AppOrderTracker.orderedPIDs(frontmost:running:bundleIDs:)` 直接使用枚举器已经解析好的 bundle ID 映射。
- 激活时最小化 / 其他 Space 的窗口先用 AX 取消最小化；AX 窗口匹配优先 `_AXUIElementGetWindow`，不可用时回退到标题 + frame。
- 设置窗口从旧的四页（General / App Switcher / Appearance / About）改为五页；排除应用表格进入 Windows 页。菜单栏 `Window Filters…` 和 `neohyperswitch://filters` 改为打开 Windows 页，原独立的 Window Filters 窗口移除。
- 菜单栏和 Dock 图标可分别关闭；两者都关闭时，重新打开应用是回到 Preferences 的入口。
- 默认使用稳定签名身份构建；`build.sh` 仍会在 `setup-signing.sh` 失败时退回 ad-hoc，并打印警告。
- 因为 bundle ID、应用名和签名变化，从 HyperSwitch NG 1.x 升级后需要重新授予一次辅助功能 / 屏幕录制权限，并删除旧的 `HyperSwitch.app`，避免两个切换器同时抢 `⌘Tab`。

### 修复

- 修复快速 `⌘Tab` 时面板一闪而过的问题：pending 阶段直接提交，不绘制面板。
- 修复松开 `⌘` 后切换慢、窗口要等一次应用激活 + AX raise 才出现的问题；SkyLight 路径把“应用置前”和“窗口设为 key”合并为一次 WindowServer 事务。
- 修复回退路径使用 `.activateAllWindows` 会把目标应用所有窗口一起拉到前台的问题。
- 修复 Preferences / Setup 可能出现在旧 Space 或被前台应用盖住的问题：`.moveToActiveSpace`、`NSApp.activate(ignoringOtherApps:)`、`orderFrontRegardless()`，下一轮 run loop 再补一次 key。
- 修复每次更新都要求重新授权辅助功能 / 屏幕录制的问题：稳定签名让 designated requirement 不再随构建变化。
- 修复打开时应用顺序查询重复扫描所有运行进程导致的额外开销（旧实现每个记住的应用一次，最多 64 次，约 15ms）。
- 修复菜单栏图标与系统“屏幕镜像”图标混淆的问题。
- 修复无标题、离屏的菜单栏应用辅助窗口（常见 500×500）出现在切换器里的问题。

### 移除

- 移除 `Delay activation`（`activationDelayMS`）设置：它是在松开 `⌘` 之后人为等待，和快速切换目标相反。
- 移除 App Switcher 设置页及其延迟、自动激活、默认窗口、图标模式等禁用/占位控件。
- 移除激活路径中的 `.activateAllWindows`。
- 移除默认的 ad-hoc 签名；需要时用 `ADHOC=1` 显式启用。
- 移除“Show full size previews on hover”等当前没有实现的禁用控件；界面不再显示无法工作的设置项。

## [1.0.0] - 2026-11-06

首个版本。基于 Swift 6.4、AppKit、ScreenCaptureKit、Accessibility 和 CGEventTap 的独立重写，不是旧版 HyperSwitch 的代码迁移。界面参考旧版 HyperSwitch 0.3.10 的紧凑横条，不是全屏网格。

### 修复：随机崩溃

- 移除旧版不安全的截图与缓存路径，窗口列表解析全部改为可选值防御式处理，不再依赖字典强制转换。
- 打开路径完全不调用 Accessibility；窗口激活时才解析 AX，并设置 0.25 秒消息超时。
- 事件 tap 超时后自动恢复；Accessibility 被撤销时停止重新启用并通知 UI，避免系统输入卡死。
- 缩略图抓取限制为最多 4 个并发，避免大量窗口同时请求压垮 WindowServer。
- 窗口解析和截图路径用 `guard`、可选值和默认值兜底，不使用强制解包。
- 增加未捕获 Objective-C 异常日志，便于定位崩溃。

### 修复：预览慢或卡住

- 打开面板时同步读取 `CGWindowList` 快照，不等待 Accessibility 或 ScreenCaptureKit，面板立即出现。
- 缩略图在后台串行状态队列中调度，最多 4 个并发抓取；已有缓存先显示，其余异步补齐。
- 内存缓存最多 80 张、总成本约 80 MB；同一窗口 1 秒内不重复抓取。
- 启动时后台预取当前可见窗口列表、应用图标和缩略图；第一次打开若预取未完成，先显示应用图标占位。
- 内容列表请求 6 秒超时；屏幕上的窗口截图 5 秒、离屏窗口 2 秒超时；超时保留并发槽位，避免继续向不健康的 WindowServer 提交，迟到回调仍由 token 校验。屏幕上的窗口优先抓取，过小的离屏工具窗口直接跳过。
- 离屏截图返回近全黑帧或缩略图不可用时，显示应用图标占位，不留下空白卡片。

### 修复：macOS 26/27 适配

- 使用 `SCScreenshotManager.captureImage` 抓取窗口，替代旧截图 API（`CGWindowListCreateImage` 在 macOS 26 起运行时符号已移除）。
- 使用现代 `NSWorkspace` / `NSRunningApplication` API 枚举应用、激活窗口。
- 构建脚本使用 ad-hoc 签名，适配本地开发和未公证分发。
- Accessibility 窗口匹配优先使用 `_AXUIElementGetWindow` 私有符号作为优化，符号不存在或调用失败时回退到标题 + 窗口 frame 匹配。

### 新增

- 紧凑单行横向预览条：每个窗口约 176pt 宽，标题居中在预览下方；1470pt 屏幕通常显示约 7 个。
- 横向条跟随选择滚动，没有分页、页码或网格视图。
- 选中项使用浅灰圆角背景、1px 浅色预览边框和 semibold 白色标题；未选中标题为 regular 白色。
- 卡片只显示预览和标题，标题为空时回退应用名；没有应用图标/应用名行，缩略图未到时预览区域显示应用图标占位。
- 静默输入搜索：键入字符跳到第一个匹配窗口，Backspace 编辑缓冲区；没有可见搜索框或过滤列表。
- 单独按 Shift 后退一个窗口，按住 Shift 每 80ms 自动重复后退；Shift+Tab 仍可用，并做了双步抑制。
- 缩略图中央叠加小应用图标；没有缩略图时显示放大的应用图标占位。
- 横条位置调整为略高于屏幕中心（约 49–50%），不再偏下。
- 键盘导航：左右逐个移动，上下按可见数量跳转，Tab / Shift+Tab 前后移动，Return 确认，Esc 取消。
- 鼠标悬停用 40ms 指针轮询和移动阈值选中，滚轮切换选择，点击卡片激活；点击条外区域取消。
- 默认只显示当前可见窗口；最小化、其他 Space 的窗口需在设置中开启离屏窗口（与旧版默认不显示最小化窗口一致）。
- 应用 MRU 按 bundle ID 持久化到 `UserDefaults`；当前前台应用第一，上一个应用第二。
- 面板使用非激活 `NSPanel`，直接设置 alpha，不依赖后台 app 的 `NSAnimationContext`；`sharingType = .none`，默认不会出现在系统截图/屏幕共享中。
- 四页设置窗口（General / App Switcher / Appearance / About）：登录启动、all-windows 开关与修饰键、当前应用窗口快捷键、激活延迟、屏幕/Space/多屏过滤、Shift 反向、缩略图尺寸/质量、隐藏动画、Dock/菜单栏显示、主题、大图标和恢复默认。
- 菜单栏 → Window Filters… 编辑排除应用的 bundle ID。
- 菜单栏状态项、权限状态与警告图标、Setup 引导窗口、Preferences 窗口。
- URL 命令：`hyperswitch-ng://show`、`hide`、`snapshot`、`preferences`、`filters`、`setup`。
- 诊断模式：`--self-test` 输出窗口/缩略图报告，`--ui-test` 输出面板截图。
- 图标生成脚本：`Scripts/make-icon.swift` 生成 `Resources/HyperSwitch.icns`。
- OSLog 与滚动文件日志（`~/Library/Logs/HyperSwitch/HyperSwitch.log`）。

### 性能

- 本机 macOS 27.0.1 预热后打开面板通常约 3–8 ms，首次打开约 15–35 ms；仅为本机验证，不构成对所有环境的兼容性保证。
- 启动后预取当前可见窗口、图标和缩略图；首次打开可能短暂显示应用图标占位，随后回填。

### 已知限制

- 默认只显示当前屏幕、当前 Space 的窗口；最小化、其他 Space、其他屏幕的窗口需在 General 设置中开启对应选项。
- 单行条通常只显示约 7 个窗口，更多窗口靠滚动而非分页；没有网格视图、页码或可见搜索框。
- 输入搜索只跳到第一个匹配，不显示过滤列表。
- 通过 `⌘Tab` 打开时，松开 `⌘` 会立即提交；要安静输入搜索，也可改用菜单栏或 `hyperswitch-ng://show` 打开。
- 并非所有窗口都能被 ScreenCaptureKit 共享，只能显示应用图标占位。
- 受 Accessibility 限制，其他 Space / Stage Manager off-stage 的窗口可能只能激活所属应用，无法精确切到窗口。
- ad-hoc 重新构建后 TCC 可能要求重新授权辅助功能 / 屏幕录制。
- 首次启动需要手动在系统设置中授权。
- 全局窗口快捷键的修饰键可选，但键固定为 Tab；当前应用快捷键固定为 `§ / \``。
- 原版 App Switcher 页的延迟激活、图标模式、默认窗口、自动激活，以及全尺寸 hover 预览、背景颜色/模糊、Sparkle 更新和匿名统计未实现，界面中保留为禁用或说明状态。
- 一个切换器实例一次只在一个屏幕上显示。
