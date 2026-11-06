# 架构

本文说明 HyperSwitch NG 的实际数据流、并发模型和修改边界。目标读者是继续开发或排查问题的人。

## 设计约束

打开路径必须同步且廉价：以 `CGWindowList` 和 `NSWorkspace` 的应用状态为主，不调用 Accessibility 或 ScreenCaptureKit；主线程只负责紧凑横向条的 UI，窗口激活在专用串行队列中执行（AX 超时 0.25 秒），缩略图在后台队列；单个窗口失败不能拖垮整个切换器；并发、缓存、请求时间都有上界；不引入旧版 HyperSwitch 的截图和缓存代码。

## 入口与生命周期

实际入口是 `Sources/HyperSwitch/main.swift`：

```swift
let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
```

`Resources/Info.plist` 中 `LSUIElement` 为 `true`，bundle ID 为 `com.hyperswitch.ng`。应用只有菜单栏图标，没有 Dock 图标。

`AppDelegate` 是装配层，负责：

- 调用 `AppSettings.shared.registerDefaults()`、`CrashReporter.install()`。
- 创建 `AppOrderTracker`、`ThumbnailService`、`SwitcherController`、`HotKeyTap`、`StatusBarController` 及 Preferences / Setup 窗口。
- 把 `HotKeyTap` 的 `onCmdTab`、`onKeyDown`、`onCommandReleased` 接到 `SwitcherController`，并在显示/隐藏时调用 `setSwitcherOpen(_:)`。
- 启动时调用 `warmUp()`，按需打开 Setup，处理 `hyperswitch-ng://` URL、权限刷新、`SMAppService` 登录项，以及 `--self-test` / `--ui-test` 诊断分流。

`AppSettings` 使用 `UserDefaults.standard`，默认值在 `registerDefaults()` 中注册；`includeOffscreenWindows` 默认 `false`。

## 总体数据流

```text
CGEventTap（独立线程）
  └─ DispatchQueue.main（只传值）
      └─ SwitcherController @MainActor
          ├─ WindowEnumerator.snapshot：CGWindowList + bundle-ID MRU
          ├─ SwitcherPanel → SwitcherView → WindowCardView（单行横条）
          └─ ThumbnailService：ScreenCaptureKit → NSCache → 卡片

提交：SwitcherController → WindowActivator → AX + NSRunningApplication
启动预热：WarmUp → 当前可见窗口 + 图标 + 缩略图
```

## 1. 按键拦截：HotKeyTap

`HotKeyTap` 创建 `.cgSessionEventTap`（`.headInsertEventTap`），监听 `keyDown`、`keyUp`、`flagsChanged`。tap 运行在专用线程 `com.hyperswitch.ng.event-tap` 上，QoS 为 `.userInteractive`。回调只读取 keyCode/flags、转换成 `KeyEventData`、`DispatchQueue.main.async` 交给主线程，避免主线程繁忙时 tap 超时。

- 关闭时只拦截不带 Control/Option 的 `⌘Tab`，返回 `nil` 吞掉并通知 `onCmdTab(shift)`；其他按键放行。
- 打开时所有 `keyDown` 转成 `KeyEventData` 并吞掉，包括其他 `⌘` 组合键；匹配的 `keyUp` 也会在关闭后短暂吞掉，避免孤立抬键事件进入后台应用。
- `flagsChanged` 检测到 Command 松开时调用 `onCommandReleased`；是否提交由 `SwitcherController` 的 `commitOnCommandRelease` 决定。
- `.tapDisabledByTimeout` 自动重新启用；`.tapDisabledByUserInput` 只在 `AXIsProcessTrusted()` 为真时重新启用，否则停止并通知 `onTapUnavailable`，避免系统输入卡死。应用在系统唤醒或会话激活时重启 tap，退出时停止。

事件 tap 需要辅助功能或输入监控权限。应用有意不关闭系统 symbolic hotkey；Secure Input 开启时系统不会把按键交给 tap，macOS 可能回退到原生 Cmd+Tab，这不是应用实现的 Carbon 兜底。

## 2. 打开与枚举：SwitcherController + WindowEnumerator

`SwitcherController` 是 `@MainActor` 类，持有面板、视图、缩略图服务、应用顺序和图标缓存。`show(backwards:currentAppOnly:commitOnCommandRelease:)` 的顺序：

1. 根据设置选择屏幕（Active/Main），并把 `NSScreen` 的 Cocoa frame 转成 Quartz 坐标；同步调用 `WindowEnumerator.snapshot(...)`。
2. `currentAppOnly` 时只保留前台应用 PID 的窗口；空列表 beep 并返回；否则保存窗口数组，默认选中第 2 个（`selectedIndex = 1`），反向打开选最后一个，只有一个窗口选 0。
3. 从 `ThumbnailService.cachedImage(for:)` 取出缓存放进 `images`。
4. 显示面板，调用 `view.beginSession()`，应用缩略图尺寸、主题和大图标设置，再更新横向条。
5. 设置 backing scale、质量对应的最大像素宽，调用 `thumbnailService.beginInteractiveSession(windows:)` 优先补齐可见窗口。

`WindowEnumerator.snapshot` 的过滤与排序：

- 默认使用 `[.optionOnScreenOnly, .excludeDesktopElements]`；开启离屏窗口时改用 `[.optionAll, .excludeDesktopElements]`。
- `includeOtherScreens == false` 时按当前屏幕的 Quartz frame 过滤窗口；`screenFrame` 由控制器转换后传入。
- 按 PID 懒加载 `NSRunningApplication`，丢弃自身进程、已终止或 activationPolicy 为 `.prohibited` 的应用，以及用户/内置排除列表中的 bundle ID。
- 丢弃 layer 非 0、alpha ≤ 0.01、宽 < 60 或高 < 40、宽高 ≥ 12000 的窗口；默认再丢弃 `kCGWindowIsOnscreen == false` 的窗口。
- 前台 PID 取自 `NSWorkspace.frontmostApplication`；若前台是本应用（accessory 测试），回退到窗口列表第一个窗口的 PID。
- 应用顺序由 `AppOrderTracker` 决定：当前前台应用第一，运行中 PID 历史随后，再使用持久化的 bundle-ID MRU，最后是其余有窗口的 PID。
- 同一应用内，屏幕上的窗口在前，其次按 `CGWindowList` 原始顺序；`zIndex` 是原始枚举下标。打开路径不做 AX 焦点窗口查询。

`AppOrderTracker` 监听 `NSWorkspace.didActivateApplicationNotification`，用 bundle ID 维护最多 64 个应用的 MRU，并写入 `UserDefaults` 的 `appOrderBundleIDs`；`reset()` 清空持久化顺序。这样重启后仍保持“当前前台第一、上一个应用第二”的顺序。

## 3. 界面：紧凑横向条

`SwitcherPanel` 是无边框非激活 `NSPanel`：`.borderless + .nonactivatingPanel`，`canBecomeKey` / `canBecomeMain` 为 `false`；层级 `.popUpMenu`，加入所有 Space 并支持全屏辅助窗口；透明、无系统阴影；直接设置 `alphaValue = 1`，不使用 `NSAnimationContext`，避免 accessory app 的后台 animator 把面板留在 alpha 0。它设置 `sharingType = .none`，因此默认不会出现在系统截图/屏幕共享画面中；`--ui-test` 通过视图渲染生成面板截图。隐藏动画可选 None / Fade，Fade 带 0.2 秒兜底 orderOut。

`SwitcherView` 是全屏透明点击层，条外点击取消；没有全屏压暗，也没有搜索框、页脚或页码。横条位于屏幕水平中央，垂直位置略高于屏幕中心（`midY - barHeight/2 - 8`，约 49–50%，带边界钳制）：

- 卡片默认 176pt 宽、约 156pt 高，间距 14pt，横条内边距 30pt / 24pt；1470pt 屏幕通常显示 7 个。缩略图尺寸设置可在 120–240pt 之间调整卡片宽度。
- 可见数量由屏幕宽度计算；选中项移出可视范围时调整 `visibleStart`，整行水平滚动，不分页；滚轮也改变选择并重置 hover gate。`pageStep` 等于当前可见数量。
- 横条和选中样式支持 System / Dark / Light 主题；深色主题为白色 0.09、alpha 0.93 的圆角矩形，选中项浅灰圆角背景，预览 1px 浅色边框，标题 semibold。浅色主题使用对应的浅色背景和深色标题。
- 卡片只包含预览和居中的标题，标题为空时使用 `WindowInfo.displayTitle`（回退应用名）；没有应用图标/应用名行。缩略图有内容时，中央叠一个小应用图标；缩略图未到时，预览区域显示放大的应用图标占位，可切换大图标；长标题有 tooltip。
- hover 使用 40ms `Timer` 轮询全局指针位置，移动阈值 16pt；键盘/滚轮导航会重置 hover gate，避免静止指针或 1px 抖动抢走键盘选择。鼠标点击仍由卡片直接激活。
- 单独按下 Shift 触发一次后退；按住 Shift 时启动 80ms 自动重复（首次延迟 350ms），松开停止。Shift+Tab 与 Shift 单独触发之间用 0.15–0.25 秒抑制窗口避免双步。

键盘处理在 `SwitcherController.handleKeyDown`：

- 带 Command：处理 `Tab`（前后移动）、`Esc`（取消），其他可打印字符也进入静默搜索；Control/Option 组合不搜索。
- 不带 Command：`Esc` 取消，`Return` / 小键盘 Enter 提交，`Tab` 前后移动（是否接受 Shift 反向由设置决定），单独 Shift 后退并支持长按重复，`←` / `→` 移动一个卡片，`↑` / `↓` 移动 `pageStep` 个卡片，Delete 删除搜索字符。
- 输入字符追加到最多 64 个字符的 `searchBuffer`，并静默跳到第一个匹配窗口（标题、应用名、bundle ID）；没有可见输入框，也没有过滤后的列表。
- `commitOnCommandRelease` 只在快捷键打开时为 true；这种模式下松开 Command 就提交。`commit` 会按设置延迟 0–1000ms（默认 60ms）再调用 `WindowActivator.activate`。

## 4. 缩略图流水线：ThumbnailService

`ThumbnailService` 是 `@unchecked Sendable`，所有可变状态由串行 `stateQueue` 保护。`onThumbnail` / `onError` 从状态队列调用，`SwitcherController` 用 `Task { @MainActor ... }` 切回主线程。

缓存与内容列表：

- `NSCache<NSNumber, CachedThumbnail>` 最多 80 张、总成本 80 MB；单张成本按 `width * height * 4` 计算，同一窗口 1 秒内不重复抓取。
- `SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false)` 获取内容列表，缓存 2 秒；如果待抓窗口不在列表里，会以 1 秒冷却强制刷新，避免新窗口永远停在应用图标占位。
- 内容请求带 generation UUID 和 6 秒超时；超时只清除 in-flight 标记，让后续请求可以重新开始，generation 防止旧请求覆盖新一次请求的结果。
- 内容请求失败时根据错误文本判断权限问题，是则设置 `permissionDenied` 并通知 UI，避免无意义重试。
- `backingScale` 由主线程在打开/预热时传入，状态队列不再访问 `NSScreen`。

抓取调度：

1. `prepare(windows:)` 用于后台预热；`beginInteractiveSession(windows:)` 用于用户打开面板，会清空旧 pending 并优先屏幕上的窗口。
2. `enqueueLocked` 跳过 `sharingState == 0`、宽或高小于 20、离屏且宽 < 120 或高 < 80、已在队列或正在抓取的窗口；ScreenCaptureKit 尚未列出的窗口会触发受冷却限制的内容列表刷新。
3. `pumpLocked` 在 `activeCaptures < 4` 时取 pending，为每个请求分配 token；屏幕上的窗口 5 秒、离屏窗口 2 秒超时。
4. 用 `SCScreenshotManager.captureImage` 抓图；宽度取质量上限和 `max(320, 窗口宽 × backingScale)` 的较小值，高度按宽高比；关闭光标和阴影，像素格式 BGRA。
5. 回调进入状态队列，`finishCaptureLocked` 先校验 token；超时先保留槽位，10 秒后仍无回调才释放槽位并重新调度，迟到回调由 token 丢弃。
6. 成功且不是离屏近空白帧时写入缓存并回调；离屏近空白帧丢弃并显示应用图标占位；失败只记录日志，权限错误则停止队列。

`resetAfterPermissionChange()` 递增 context generation，清空内容列表、缓存、pending、in-flight、token 和超时计数。修改缩略图质量或尺寸会清空缓存，因为像素尺寸变了。

## 5. 激活：WindowActivator

`WindowActivator.activate` 把 `activateSync` 派发到专用串行队列 `com.hyperswitch.ng.window-activator`，避免 AX 卡住主线程或事件 tap。`activateSync` 按以下顺序执行：

1. 用 PID 找回 `NSRunningApplication`，已终止则记录错误返回；被隐藏则先 `unhide()`。
2. 创建 `AXUIElementCreateApplication(pid)`，设置 `AXUIElementSetMessagingTimeout(..., 0.25)`。
3. 用 `_AXUIElementGetWindow` 私有符号（`dlsym` 查找）把 AX 窗口映射到 `CGWindowID`；符号不存在不算失败。
4. 回退匹配：遍历 `kAXWindowsAttribute`，要求标题一致（都为空也算）且 position/size 与 CGWindowList frame 在 24 点容差内。
5. 找到 AX 窗口后，若处于最小化则写 `kAXMinimizedAttribute = false`。
6. `NSRunningApplication.activate(options: [.activateAllWindows])`，再设置 `kAXFrontmostAttribute = true`。
7. 执行 `kAXRaiseAction`，再对窗口设置 `kAXMainAttribute` / `kAXFocusedAttribute`；激活阶段不再给 app 写 `kAXFocusedWindowAttribute`。找不到 AX 窗口时只激活所属应用。

## 6. 并发与失败处理

| 位置 | 机制 |
| --- | --- |
| UI 状态 | 控制器和视图均为 `@MainActor`；窗口激活使用专用串行队列 |
| 事件 tap | 专用线程 + 主线程派发；超时恢复；权限撤销时不再盲目重启 |
| 窗口枚举 | 同步读取 CGWindowList；不调用 AX |
| 缩略图状态 | 串行 `stateQueue`，最多 4 个并发抓取 |
| 悬停选中 | 40ms Timer + 指针移动阈值，不依赖非激活面板的 mouse-moved 事件 |
| 迟到回调 | 每窗口 UUID token，超时后旧回调失效 |
| 内容列表 | generation UUID + 6 秒超时 + 2 秒缓存 |
| 单窗口截图 | 屏幕 5 秒 / 离屏 2 秒超时；错误隔离；权限错误停止队列 |
| 缓存 | `NSCache` 线程安全，80 张 / 80 MB 上限 |
| 日志 | `os.Logger` + 1 MB 滚动文件日志；未捕获 Obj-C 异常单独记录 |

## 7. 性能与预热

`SwitcherController.warmUp()` 在启动时调用 `thumbnailService.warmUp()`，并在下一个 main runloop 执行 `prefetchPreviews()`：枚举当前可见窗口（`includeOffscreen: false`），预取应用图标，设置缩略图质量并调用 `prepare(windows:)`。第一次打开如果预取尚未完成，卡片先显示应用图标占位，缩略图回调到达后自动替换。

本机 macOS 27.0.1 上，预热后的面板打开延迟通常约 3–8 ms；应用刚启动后的第一次打开约 15–35 ms（窗口表面首次创建，受系统负载影响）。`show` 会记录 total、snapshot、images、panel、layout 各阶段耗时。面板直接设置 alpha、没有全屏网格和全屏压暗层，也减少了首帧布局工作。以上为本机测量，不构成对所有 macOS 27 环境的保证。

## 文件地图

除特别说明外，路径相对于 `Sources/HyperSwitch/`。

| 文件 | 职责 |
| --- | --- |
| `main.swift` | 创建 `NSApplication`、`AppDelegate`，设置 `.accessory` 后启动 |
| `AppDelegate.swift` | 装配服务、事件 tap、菜单栏、窗口、URL、登录项、诊断分流 |
| `AppSettings.swift` | `UserDefaults` 设置、快捷键/屏幕/主题/缩略图默认值、恢复默认 |
| `Models/WindowInfo.swift` | `WindowInfo`（含标题回退）和 `KeyEventData` |
| `Services/HotKeyTap.swift` | CGEventTap 创建、可配置全局快捷键、线程、事件转换、opening 队列、权限撤销检测 |
| `Services/WindowEnumerator.swift` | CGWindowList 快照、过滤、MRU 排序，不调用 AX |
| `Services/ThumbnailService.swift` | SCK 抓图、屏幕优先、并发、缓存、5/2 秒超时 |
| `Services/WindowActivator.swift` | 按需 AX 匹配、取消最小化、提升/聚焦窗口 |
| `Services/AppOrderTracker.swift` | 持久化 bundle-ID 应用 MRU |
| `Services/AppIconCache.swift` | 应用图标缓存与预取 |
| `Services/Permissions.swift` | 权限预检、请求、打开系统设置 |
| `Services/Diagnostics.swift` | OSLog、文件日志、崩溃日志 |
| `SelfTest.swift` | `--self-test` / `--ui-test` 诊断，生成报告和截图 |
| `UI/SwitcherController.swift` | 状态机、打开/关闭、键盘、静默搜索、提交、预热 |
| `UI/SwitcherPanel.swift` | 非激活面板、直接 alpha、屏幕定位 |
| `UI/SwitcherView.swift` | 紧凑横条、可见窗口滚动、40ms 悬停计时器 |
| `UI/WindowCardView.swift` | 预览 + 居中标题、选中样式、应用图标占位 |
| `UI/StatusBarController.swift` | 菜单栏、权限状态、登录项、重置入口 |
| `UI/PreferencesWindowController.swift` | 四页设置：General / App Switcher / Appearance / About |
| `UI/WindowFiltersWindowController.swift` | 排除应用 bundle ID 的编辑窗口 |
| `UI/OnboardingWindowController.swift` | 权限引导、Recheck、Relaunch |
| `Resources/Info.plist`（仓库根目录） | bundle ID、LSUIElement、图标、URL scheme、版本 |
| `Scripts/make-icon.swift`（仓库根目录） | 生成 `Resources/HyperSwitch.icns` |
| `build.sh` / `Makefile`（仓库根目录） | release 构建、组装 `.app`、ad-hoc 签名、常用命令 |

## 权限、签名与兼容性

- 辅助功能用于拦截 `⌘Tab` 和 AX 提升窗口；屏幕录制用于缩略图；输入监控是可选的补充授权。
- 没有屏幕录制权限时切换仍可用，只是全部显示应用图标占位。
- `build.sh` 执行 `swift build -c release`，复制可执行文件、`Info.plist` 和可选的 `HyperSwitch.icns` 到 `dist/HyperSwitch.app`，再 `codesign --sign -`；没有 Developer ID 公证。
- ad-hoc 签名每次构建的代码哈希可能变化，TCC 可能要求重新授权。
- 部署目标 macOS 14；`Package.swift` 使用 Swift tools 6.0，target 开启 `.swiftLanguageMode(.v5)`，由 Swift 6.4 工具链构建。
- 更细的 macOS 26/27 API 状态、限制和测试清单见 [MACOS27-NOTES.md](MACOS27-NOTES.md)。

## 修改时注意

- 不要在 `WindowEnumerator.snapshot` 里加入 Accessibility 或 ScreenCaptureKit 调用；打开路径必须保持同步。
- 横条保持单行、固定卡片宽度和跟随选择滚动；不要重新引入网格、分页或常驻搜索框。
- hover 修改继续走 40ms 指针轮询和移动阈值，不要依赖非激活面板的 mouse-moved 事件。
- 新缩略图抓取继续走 `stateQueue`、4 并发、5/2 秒超时和 token 校验，不要绕过。
- 单窗口错误不要升级为全局失败；保留其他窗口的抓取。
- 改 bundle ID 会同时影响 TCC 记录、UserDefaults 域和 URL scheme，需同步更新文档与脚本。
