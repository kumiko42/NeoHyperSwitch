# 更新日志

本项目遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/) 的结构，版本号使用语义化版本。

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
- Secure Input 开启时事件 tap 收不到按键，macOS 可能回退到原生 `⌘Tab`；应用不关闭系统快捷键，也没有 Carbon 热键兜底。
- 并非所有窗口都能被 ScreenCaptureKit 共享，只能显示应用图标占位。
- 受 Accessibility 限制，其他 Space / Stage Manager off-stage 的窗口可能只能激活所属应用，无法精确切到窗口。
- ad-hoc 重新构建后 TCC 可能要求重新授权辅助功能 / 屏幕录制。
- 首次启动需要手动在系统设置中授权。
- 全局窗口快捷键的修饰键可选，但键固定为 Tab；当前应用快捷键固定为 `§ / \``。
- 原版 App Switcher 页的延迟激活、图标模式、默认窗口、自动激活，以及全尺寸 hover 预览、背景颜色/模糊、Sparkle 更新和匿名统计未实现，界面中保留为禁用或说明状态。
- 一个切换器实例一次只在一个屏幕上显示。
