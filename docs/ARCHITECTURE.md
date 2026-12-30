# 架构

本文说明 NeoHyperSwitch 的实际数据流、并发模型和修改边界。目标读者是继续开发或排查问题的人。旧版 HyperSwitch NG 的路径已全部迁移到 `Sources/NeoHyperSwitch/`。

## 设计约束

打开路径必须同步且廉价：以 `CGWindowList` 和 `NSWorkspace` 的应用状态为主，不调用 Accessibility 或 ScreenCaptureKit；主线程只负责预览网格的 UI，窗口激活在专用串行队列中执行（AX 超时 0.25 秒），缩略图在后台队列；单个窗口失败不能拖垮整个切换器；并发、缓存、请求时间都有上界；不引入旧版 HyperSwitch 的截图和缓存代码。

## 入口与生命周期

实际入口是 `Sources/NeoHyperSwitch/App/main.swift`：

```swift
let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
```

`Resources/Info.plist` 中 `LSUIElement` 为 `true`，bundle ID 为 `io.github.kumiko42.neohyperswitch`，`NSAppSleepDisabled` 为 `true`。应用默认只有菜单栏图标，可在设置中改为同时显示 Dock 图标。URL scheme 同时声明 `neohyperswitch` 和旧版 `hyperswitch-ng`。

`AppDelegate` 是装配层，负责：

- 调用 `AppSettings.shared.registerDefaults()`、`migrateLegacyDefaultsIfNeeded()`、`CrashReporter.install()`、`ProcessPriority.start()`。
- 创建并启动 `FocusTracker`，创建 `ThumbnailService`、`SwitcherController`、`HotKeyTap`、`StatusBarController` 及 Preferences / Setup 窗口（Window Filters 入口打开 Preferences 的 Windows 页）。
- 把 `HotKeyTap` 的 `onCmdTab`、`onKeyDown`、`onCommandReleased`、`onShiftChanged` 接到 `SwitcherController`，并在会话打开/关闭时调用 `setSwitcherOpen(_:)`。
- 启动时调用 `warmUp()`，按需打开 Setup，处理 `neohyperswitch://` / `hyperswitch-ng://` URL、权限刷新、`SMAppService` 登录项，以及 `--self-test` / `--switch-test` / `--ui-test` 诊断分流。
- `applicationShouldHandleReopen` 在应用已运行时显示 Preferences；这是菜单栏和 Dock 图标都隐藏后回到设置的入口。
- 监听系统唤醒和会话激活，重启事件 tap。

`AppSettings` 使用 `UserDefaults.standard`，默认值在 `registerDefaults()` 中注册。关键默认值：`showDelayMS = 120`、`includeAllWindows = true`、`includeOffscreenWindows = false`、`includeOtherScreens = false`。首次启动会从旧 `com.hyperswitch.ng` 域导入一次已知键（含应用顺序），旧域保持不动。

## 总体数据流

```text
CGEventTap（独立线程，.userInteractive）
  └─ DispatchQueue.main（只传值）
      └─ SwitcherController @MainActor
          ├─ pending 阶段
          │   ├─ WindowQuery.fromSettings(...)
          │   ├─ WindowEnumerator.snapshot
          │   │   └─ WindowServer（列表）→ WindowFilter（过滤）→ WindowOrdering（次序）
          │   ├─ SwitcherPanel.prepare + SwitcherView 布局（屏幕外，不绘制）
          │   └─ ThumbnailService.beginInteractiveSession（异步）
          ├─ showDelay 到期 → panel.reveal()（visible 阶段）
          ├─ SwitcherPanel → SwitcherView → WindowCardView（自动换行网格）
          └─ commit → WindowActivator
                       ├─ SkyLight.focus（私有 API，一次 WindowServer 事务）
                       └─ 回退：NSRunningApplication.activate + AX raise

焦点：自己的切换 / NSWorkspace 激活 / AX 焦点监听 → FocusTracker → FocusHistory
缩略图：ScreenCaptureKit → NSCache → 逐张回填卡片
进程：ProcessPriority 进程级 activity + 会话级 .latencyCritical
```

## 1. 按键拦截：HotKeyTap

`HotKeyTap` 创建 `.cgSessionEventTap`（`.headInsertEventTap`），监听 `keyDown`、`keyUp`、`flagsChanged`。tap 运行在专用线程 `io.github.kumiko42.neohyperswitch.event-tap` 上，QoS 为 `.userInteractive`。回调只读取 keyCode/flags、转换成 `KeyEventData`、`DispatchQueue.main.async` 交给主线程，避免主线程繁忙时 tap 超时。

- 关闭时只拦截配置匹配的 `⌘Tab`（或当前应用快捷键），返回 `nil` 吞掉并通知 `onCmdTab(shift, currentApp)`；其他按键放行。修饰键可配置为 Command / Control / Option，键固定为 Tab；当前应用键默认是 keyCode 50（Tab 上方的 `` ` ``）。
- 打开时所有 `keyDown` 转成 `KeyEventData` 并吞掉，包括其他 `⌘` 组合键；匹配的 `keyUp` 也会在关闭后短暂吞掉，避免孤立抬键事件进入后台应用。
- 启动/打开有一个短 `opening` 窗口：tap 在面板真正打开前就吞掉按键并排队（最多 16 个），`setSwitcherOpen(true)` 时再回放到主线程，避免按键泄漏到后台应用。
- `flagsChanged` 检测 Shift 变化并通知 `onShiftChanged`；打开面板的那个修饰键松开时调用 `onCommandReleased`，是否提交由 `SwitcherController` 的 `commitOnCommandRelease` 决定。
- `.tapDisabledByTimeout` 自动重新启用；`.tapDisabledByUserInput` 只在 `AXIsProcessTrusted()` 为真时重新启用，否则停止并通知 `onTapUnavailable`，避免系统输入卡死。应用在系统唤醒或会话激活时重启 tap，退出时停止。

事件 tap 需要辅助功能或输入监控权限。平时应用不关闭系统 symbolic hotkey，只靠 tap 吞掉 `⌘Tab`。

Secure Input 开启时（密码框、锁屏，或 Chrome / ChatGPT 这类应用失焦后没释放），系统不把按键交给任何 tap。`SecureInputHotKeys`（`System/SecureInputHotKeys.swift`）每 0.25 秒检查 `IsSecureEventInputEnabled()`，开启期间：

- 用私有 `CGSSetSymbolicHotKeyEnabled` 关闭 symbolic hotkey 1 / 2（`⌘Tab` / `⌘⇧Tab`），当前应用快捷键是 `` ⌘` `` 时再关闭 6；
- 用 Carbon `RegisterEventHotKey` 注册配置的切换快捷键及其 Shift 版本，触发后走和 tap 相同的 `handleCmdTab` / `handleKeyDown`；
- 面板打开期间额外注册「修饰键 + Esc / Return / ←→↑↓」，关闭时立即注销，避免在密码框里抢走 `⌘←` 等编辑快捷键；
- 松开修饰键仍由 `SwitcherController` 的 `CGEventSource.flagsState` 轮询提交。

Secure Input 释放、`applicationWillTerminate`、SIGTERM / SIGINT / SIGHUP 时注销热键并恢复 symbolic hotkey；启动时无条件恢复一次 1 / 2 / 6，以防上次崩溃留下关闭状态（该状态只在 WindowServer 内存里，注销也会清掉）。持有者 PID 来自 `CGSessionCopyCurrentDictionary()` 的 `kCGSSessionSecureInputPID`，只用于日志。

## 2. 会话状态机：SwitcherController

`SwitcherController` 是 `@MainActor` 类，持有一个会话从 `⌘Tab` 到提交的完整状态。会话有两个阶段：

- **pending**：窗口列表已枚举、选中项已确定、面板已按目标屏幕完成布局并准备好缩略图请求，但面板还没有上屏，用户看不到任何东西。
- **visible**：`revealPanel()` 已调用，面板上屏，鼠标悬停和点击才开始生效。

`isOpen` 表示会话存在（pending 或 visible），`isPanelVisible` 表示面板已经上屏。`show(backwards:currentAppOnly:heldModifiers:revealDelay:)` 的顺序：

1. 根据设置选择屏幕（Active/Main），把 `NSScreen` 的 Cocoa frame 转成 Quartz 坐标；同步调用 `WindowEnumerator.snapshot(.fromSettings(...))`。
2. `currentAppOnly` 时只保留前台应用的窗口；空列表 beep 并返回；否则保存 `WindowSnapshot`，选中项由 `initialIndex(backwards:)` 决定：上一个使用的窗口，反向打开选最后一个。
3. 清空上一次会话的 `images`；缓存缩略图在第 5 步布局时才取。
4. 设置 `isOpen = true`、`isPanelVisible = false`，调用 `ProcessPriority.beginInteractiveSession()`，并通知 `HotKeyTap` 现在所有键都归会话处理。
5. 布局推迟到下一个 run loop（`preparePanelIfNeeded()`）：如果 `⌘` 已经松开（快速轻按），松键事件先被处理，直接提交、完全不做布局，也不请求缩略图；否则在 reveal 之前完成。布局时 `panel.prepare(on: screen)` 只设置 frame 和 alpha（并把仍在淡出的上一个面板撤下），不 `orderFront`；`view.beginSession()`、缩略图尺寸、主题、图标设置和窗口数据都在屏幕外完成。`revealPanel()` 会先确保布局完成。外部点击监听在 pending 阶段就开始，点击别处会取消而不是在松键时切换。
6. `revealDelay <= 0` 时立即 `revealPanel()`；否则用 `DispatchWorkItem` 在 `showDelayMS` 后揭示。这正是“快速 `⌘Tab` 不闪面板”的实现：准备成本已经付掉，揭示只剩下一次 `orderFrontRegardless()`。

`revealPanel()` 是第二阶段：取消延迟任务，设置 `isPanelVisible = true`，重新设置 hover gate（避免静止指针抢走键盘选择），调用 `panel.reveal()`，并安装全局点击监视器。

按键行为集中在 `handleKeyDown`：

- 面板尚未显示时，`Tab` 和 `⌘` + 反引号键属于“静默循环键”，只移动选择，不揭示面板；方向键、可打印字符、`Backspace` 会先 `revealPanel()`。`Esc` 和 `Return` 属于提交/取消键，不强制揭示。
- `Tab` 和当前应用键（`` ` ``）前后移动，`Esc` 取消，`Return` / 小键盘 Enter 提交，单独 Shift 后退并支持长按重复，`←` / `→` 移动一个卡片，`↑` / `↓` 按网格行移动（`SwitcherView.verticalNeighbor(of:down:)`，到头时回到另一端同一列，最后一行不满时取最后一个）。
- 字母和数字进入打字查找。除了打开面板的修饰键，还按着别的修饰键时不算，但仍然吞掉。`KeyboardLayout` 把 keyCode 换成字母，不用事件自带的字符，否则按着 `⌥` 或开着中文输入法时会得到别的字符。
- `WindowSearch` 决定跳到哪个窗口：应用名开头或首字母 → 应用名里的词 → 标题开头 → 标题里的词 → bundle ID 中开发者之后的部分。中文用系统的 `CFStringTransform` 转成拼音，每个字算一个词。一串字母能匹配时，它的每个前缀也能匹配，否则逐字输入会卡在半路。新字母接不上前面的时，从它重新找起；停顿 1.2 秒也会重新开始。没有可见输入框，也没有过滤后的列表。
- `heldModifiers` 是打开面板的快捷键的修饰键，松开它就提交；从菜单或 URL 打开时为空，不会自动提交。标志位变化由 tap 的 `flagsChanged` 主路径处理；另有一个 0.02 秒轮询作为安全网（延迟 0.12 秒启动），防止面板打开前或 tap 重启时丢失松键事件。
- `commit` 不再有激活延迟：先 `close()`（停止轮询、取消 reveal、隐藏面板、结束会话 activity），用 `FocusTracker.recordSwitch` 记下目标，然后立即调用 `WindowActivator.activate(target)`；本应用自己的窗口走 `WindowPresenter.bringToFront`。切换后 1.2 秒再预取一次缩略图。

`close()` 会取消 `revealWorkItem`，所以 pending 阶段释放 `⌘` 不会先显示再隐藏；面板从未上屏，提交路径与普通提交相同。

## 3. 窗口枚举与次序

`WindowEnumerator.snapshot` 是三步流水线，每一步各在一个文件里：

1. `WindowServer`：`CGWindowListCopyWindowInfo` 的类型化包装，得到从前到后的 `ServerWindow`。
2. `WindowFilter`：决定哪些窗口值得切换，得到 `WindowInfo`。应用对象由 `RunningApplications` 按 PID 缓存，否则每次打开都要向 LaunchServices 逐个查询，约占枚举时间的一半。
3. `WindowOrdering`：纯函数，决定次序、当前窗口和快速 `⌘Tab` 的目标。

`WindowQuery` 由 `AppSettings` 在每次打开时构建，分为 `scope`（过滤）和 `ordering`（次序、屏幕、是否只列前台应用）。

### 过滤

- 默认使用 `[.optionOnScreenOnly, .excludeDesktopElements]`；开启离屏窗口时改用 `[.optionAll, .excludeDesktopElements]`。只取屏幕上的窗口明显比遍历完整窗口列表便宜；本机屏幕窗口的 `CGWindowListCopyWindowInfo` 通常约 1ms。
- `includeOtherScreens == false` 时按当前屏幕的 Quartz frame 过滤窗口；`screenFrame` 由控制器转换后传入。
- 基础过滤：`windowID > 0`、alpha > 0.01、宽 ≥ 60 / 高 ≥ 40、宽高 < 12000；按 PID 懒加载 `NSRunningApplication`，丢弃已终止或用户排除列表中的 bundle ID。
- 层级：始终接受 normal（layer 0）；`includeAllWindows` 为真时再接受 floating（layer 3）和 modal-panel（layer 8）。floating / modal 必须是屏幕上的窗口；有标题才保留，layer 8 的窗口即使无标题，只要至少 160×100（无标题 alert）也保留。这样不会把大量无标题 HUD、覆盖层收进来。
- 自身窗口：只有 `includeAllWindows` 为真、且窗口当前可见且 level 为 normal 时才列出（Preferences / Setup）。切换器面板自己在 pop-up-menu 层级，不会通过层级检查。
- `activationPolicy == .regular`：正常接受。
- `activationPolicy == .accessory`：保留菜单栏应用的真实窗口；离屏、无标题的辅助窗口直接丢弃（常见 500×500），无论是否开启 Mission Control 模式。
- `activationPolicy == .prohibited`：后台代理和 XPC 服务，例如打开/保存面板服务。只有 `includeAllWindows` 为真、窗口在屏幕上且至少 160×100 时才接受。
- 离屏窗口：应用会留着许多已关闭或从未显示的窗口。只有最小化的、随应用隐藏的、在其他 Space 上的才列出（`isOpenSomewhere`，用 `SLSCopySpacesForWindows` 查询所在 Space）。台前调度会把打开的窗口收到一旁，开启时只排除从未显示过的。`FocusTracker` 不做这项过滤，因为刚要出现的窗口也还不在屏幕上。
- 内置排除列表始终生效：Dock、Control Center、Notification Center、WindowManager、SystemUIServer、wallpaper agent、Spotlight、loginwindow、`com.apple.TextInputUI.xpc.CursorUIViewService`、`com.apple.SafariPlatformSupport.Helper`。

### 次序

`FocusHistory` 记录每个窗口最近一次获得焦点的先后。`WindowOrdering.arrange` 据此排列：

- 当前窗口第一；其余有记录的窗口按最近使用排序；没有记录的窗口排在后面，依次按是否在屏幕上、应用最近使用顺序（按 bundle ID 持久化）、层叠顺序。
- `WindowSortMode.groupedByApp` 在这个结果上把同一应用的窗口收拢到该应用第一个窗口的位置。
- 不论哪种方式，快速 `⌘Tab` 的目标（`previousID`）都是上一个使用的窗口。排序方式只影响卡片位置。
- 当前窗口在屏幕过滤**之前**确定。它不在列表里时（在另一块屏幕上，或前台应用没有窗口），选中第一张卡片。
- 焦点未知时，前台应用最上层的普通窗口算当前窗口；浮动面板总在最上层，只有没有其他窗口时才算。

### 焦点跟踪

`FocusTracker` 把三个来源写进 `FocusHistory`：

| 来源 | 特点 |
| --- | --- |
| 自己的切换（`recordSwitch`） | 准确、即时。之后 1 秒内优先于系统报告，因为 `NSWorkspace` 会滞后；否则连按两次 `⌘Tab` 会出错 |
| `didActivateApplicationNotification` | 只知道应用。先取该应用最上层的窗口作为猜测；层叠顺序可能还没更新 |
| `FocusedWindowObserver`（AX） | 应用内的焦点变化。只监听前台应用；挂上监听后再查询一次当前焦点窗口，两者之间不会漏掉变化 |

一次点击通常产生多个报告，例如先激活 Chrome（旧窗口短暂显得有焦点），再聚焦被点的窗口。如果都记下来，错误的窗口就会排到第二位。因此激活后 0.5 秒内的报告会从激活前的次序（`baseline`）重新推导，替换掉猜测，而不是叠加。

AX 报告带有发生时间：解析窗口需要一次跨进程往返，用户可能已经离开该应用，这样的报告会排到当前窗口后面。被更新的切换取代的激活确认会被忽略。

`FocusedWindowObserver` 对目标应用的所有调用都在自己的串行队列上，超时 0.25 秒；应用无响应只会让焦点跟踪变慢。应用刚启动时最多重试 3 次；不支持焦点通知的应用改用主窗口通知，再不行就以层叠顺序为准。

## 4. 界面：自动换行的预览网格

`SwitcherPanel` 是无边框非激活 `NSPanel`：`.borderless + .nonactivatingPanel`，`canBecomeKey` / `canBecomeMain` 为 `false`；层级 `.popUpMenu`，加入所有 Space 并支持全屏辅助窗口；透明、无系统阴影；直接设置 `alphaValue = 1`，不使用 `NSAnimationContext` 做显示，避免 accessory app 的后台 animator 把面板留在 alpha 0。它设置 `sharingType = .none`，但较新的 macOS 不保证遵守；`--ui-test` 通过视图渲染生成面板截图。隐藏动画可选 None / Fade，Fade 带 0.2 秒兜底 `orderOut`。

`prepare(on:)` 只做尺寸和 alpha 准备，`reveal()` 才调用 `displayIfNeeded()` + `orderFrontRegardless()`。这样 pending 阶段不会触发窗口表面首次合成。

`SwitcherView` 是全屏透明点击层，条外点击取消；没有全屏压暗，也没有搜索框、页脚或页码。横条位于屏幕水平中央，垂直位置略高于屏幕中心（`midY - barHeight/2 - 8`，约 49–50%，带边界钳制）：

- 卡片默认 176pt 宽、约 156pt 高，间距 14pt，横条内边距 30pt / 24pt；1470pt 屏幕通常显示 7 个。缩略图尺寸设置可在 120–240pt 之间调整卡片宽度。
- 列数 = 屏幕宽度（左右各留 40pt）能放下的卡片数，且不超过窗口数；行数 = 需要的行数与屏幕高度（上下各留 56pt，避开菜单栏和 Dock）能放下的行数中较小者。窗口多于可见格数时按整行滚动（`firstVisibleRow`），保证选中行可见，条右侧显示 4pt 宽的滚动指示。最后一行不满时左对齐，保证上下移动列对齐。滚轮逐个改变选择并重置 hover gate。
- 性能：卡片视图是复用池，第一次需要更多格子时才创建，之后不再分配；选中项变化但不需要滚动时，`select(index:)` 只重绘新旧两张卡片，不重新布局整个网格。
- 横条和选中样式支持 System / Dark / Light 主题；深色主题为白色 0.09、alpha 0.93 的圆角矩形，选中项浅灰圆角背景，预览 1px 浅色边框，标题 semibold。浅色主题使用对应的浅色背景和深色标题。
- 卡片只包含预览和居中的标题，标题为空时使用 `WindowInfo.displayTitle`（回退应用名）；没有应用图标/应用名行。缩略图有内容时，中央叠一个应用图标，大小由 `AppSettings.appIconBadge`（None / Small / Medium / Large）决定；缩略图未到时，预览区域显示放大的应用图标占位，可切换大图标；长标题有 tooltip。
- hover 使用 40ms `Timer` 轮询全局指针位置，移动阈值 16pt；键盘/滚轮导航会重置 hover gate，避免静止指针或 1px 抖动抢走键盘选择。`SwitcherController.select(index:)` 还有 `isPanelVisible` 守卫，pending 阶段悬停不算数。鼠标点击仍由卡片直接激活。
- 单独按下 Shift 触发一次后退；按住 Shift 时启动 80ms 自动重复（首次延迟 350ms），松开停止。Shift+Tab 与 Shift 单独触发之间用 0.15–0.25 秒抑制窗口避免双步。

## 5. 缩略图流水线：ThumbnailService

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
6. 成功且不是近空白帧时写入缓存并回调。近空白帧一律丢弃，不覆盖已有的预览：Steam 这类应用被挡住时停止绘制，系统会返回全黑的图。失败只记录日志，权限错误则停止队列。

因为有些应用只有露在外面时才抓得到，焦点每次移动 1 秒后都会补抓一次当前窗口，还是没有预览就在 2 秒后再试一次（`SwitcherController.focusDidChange`，只抓这一个）。

`AppIconCache` 负责图标。`Steam Helper` 这类辅助进程自己没有图标，就沿路径向上找它所属的应用；外层包的名字不一定以 `.app` 结尾，所以按 `Info.plist` 里有没有图标判断。

`resetAfterPermissionChange()` 递增 context generation，清空内容列表、缓存、pending、in-flight、token 和超时计数。修改缩略图质量或尺寸会清空缓存，因为像素尺寸变了。

## 6. 激活：SkyLight 快路径 + WindowActivator 回退

`WindowActivator.activate` 把 `activateSync` 派发到专用串行队列 `io.github.kumiko42.neohyperswitch.window-activator`（QoS `.userInteractive`），避免 AX 卡住主线程或事件 tap。`activateSync` 按以下顺序执行：

1. 用 PID 找回 `NSRunningApplication`，已终止则记录错误返回；被隐藏则先 `unhide()`。
2. 创建 `AXUIElementCreateApplication(pid)`，设置 `AXUIElementSetMessagingTimeout(..., 0.25)`。
3. 如果窗口不在屏幕上（最小化或其他 Space），先通过 AX 找到窗口并取消最小化。`kAXRaiseAction` 对最小化窗口通常是 no-op，所以必须先做这一步；AX 窗口匹配优先 `_AXUIElementGetWindow`（`dlsym`，封装在 `AXWindow`），失败时用“标题一致 + position/size 在 24 点容差内”回退。
4. `SkyLight.focus(windowID:pid:)`：`GetProcessForPID` 拿到 `ProcessSerialNumber`，调用 `_SLPSSetFrontProcessWithOptions(&psn, windowID, kCPSUserGenerated)`，再构造两条 `SLPSPostEventRecordTo` 记录把该窗口设为 key。成功时整个“应用置前 + 选中窗口置前 + 设 key”是一次 WindowServer 事务。
5. `SkyLight` 不可用或被拒绝时回退：`NSRunningApplication.activate(options: [])`（不再使用 `.activateAllWindows`），再设置应用的 `kAXFrontmostAttribute = true`。
6. 随后（快路径也会执行）对该窗口 `kAXRaiseAction`，并设置窗口自己的 `kAXMainAttribute` / `kAXFocusedAttribute`；不再给 app 写 `kAXFocusedWindowAttribute`，很多应用不支持。回退路径中找不到 AX 窗口时只激活所属应用。
7. 记录总耗时、front 阶段耗时和使用的路径（`SkyLight` / `NSRunningApplication`）。

`SkyLight` 的所有符号都在运行时用 `dlsym` 解析：`setFrontProcess`、`postEventRecord`、`getProcessForPID` 任一缺失，`isAvailable` 为 false，激活自动走公开路径。`--self-test` 会报告 `SkyLight fast activation available`。私有 API 随 macOS 版本变化是已知风险，但不会导致应用无法切换。

`SkyLight.windowFlags(of:)` 一次查询所有候选窗口的系统标记：bit 60 是最小化，bit 39 是随应用一起被 `⌘H` 隐藏，bit 9 是点击穿透（`ignoresMouseEvents`）。`CGWindowList` 不提供这两项，AX 能查到最小化但不能放在打开路径上。约 15 个屏幕上的窗口耗时约 0.1 ms。查不到时 `WindowFilter` 不区分最小化和其他离屏窗口，任一选项打开就都列出。最小化窗口永远排在最后；点击穿透的窗口算作浮动窗口，不会成为“当前窗口”。

本应用自己的窗口（Preferences / Setup）不交给 `WindowActivator`：`WindowPresenter.bringToFront` 先插入 `.moveToActiveSpace` 并移除 `.canJoinAllSpaces`，必要时居中或取消最小化，然后 `NSApp.unhide`、`NSApp.activate(ignoringOtherApps:)`、`makeKeyAndOrderFront` 和 `orderFrontRegardless`，下一轮 run loop 再补一次 key。`applicationShouldHandleReopen` 在应用已运行时通过这条路径显示 Preferences，是菜单栏和 Dock 图标都隐藏时的入口。

## 7. 进程优先级

macOS 没有公开 API 让一个普通应用“比其他应用优先”。这里能做的，是避免系统把一个空闲的 `LSUIElement` 应用降级：

- `Info.plist` 的 `NSAppSleepDisabled` 让应用退出 App Nap。
- `ProcessPriority.start()` 在进程生命周期内持有 `.userInitiatedAllowingIdleSystemSleep` activity，阻止 App Nap 和自动终止，但**不会阻止系统睡眠**。
- 每次切换器会话额外持有 `.latencyCritical` activity，保证 command-release 轮询、Shift 重复和 reveal 定时器按时触发；`close()` 时结束。
- 事件 tap 线程和激活队列使用 `.userInteractive` QoS；缩略图状态队列使用 `.userInitiated`；主线程本来就在 `.userInteractive` 级别。

这些措施的实际效果是“后台不被打入冷宫”，不是抢占其他应用的 CPU 优先级。

## 8. 并发与失败处理

| 位置 | 机制 |
| --- | --- |
| UI 状态 | 控制器和视图均为 `@MainActor`；窗口激活使用专用串行队列 |
| 事件 tap | 专用线程 + 主线程派发；opening 队列；超时恢复；权限撤销时不再盲目重启 |
| 窗口枚举 | 同步读取 CGWindowList；不调用 AX |
| 焦点监听 | 专用串行队列调用 AX，0.25 秒超时；结果回主线程写入 `FocusHistory` |
| 缩略图状态 | 串行 `stateQueue`，最多 4 个并发抓取 |
| 悬停选中 | 40ms Timer + 指针移动阈值，不依赖非激活面板的 mouse-moved 事件 |
| 迟到回调 | 每窗口 UUID token，超时后旧回调失效 |
| 内容列表 | generation UUID + 6 秒超时 + 2 秒缓存 |
| 单窗口截图 | 屏幕 5 秒 / 离屏 2 秒超时；错误隔离；权限错误停止队列 |
| 缓存 | `NSCache` 线程安全，80 张 / 80 MB 上限 |
| 会话延迟 | `DispatchWorkItem` 可取消；`close()` 立即取消，pending 阶段不会误显示 |
| 松键检测 | `flagsChanged` 主路径 + 0.02 秒轮询安全网 |
| 进程优先级 | 进程级 activity + 会话级 `.latencyCritical` |
| 日志 | `os.Logger` + 1 MB 滚动文件日志；未捕获 Obj-C 异常单独记录 |

## 9. 性能与预热

`SwitcherController.warmUp()` 在启动时调用 `thumbnailService.warmUp()`，并在下一个 main runloop 执行 `prefetchPreviews()`：枚举当前可见窗口（`includeOffscreen: false`），预取应用图标，设置缩略图质量并调用 `prepare(windows:)`。第一次打开如果预取尚未完成，卡片先显示应用图标占位，缩略图回调到达后自动替换。

本机 macOS 27.0.1 上，预热后的面板打开延迟通常约 3–8 ms；应用刚启动后的第一次打开约 15–35 ms（窗口表面首次创建，受系统负载影响）。快速 `⌘Tab` 不显示面板，只有枚举、布局和提交，因此没有首帧合成成本。`show` 会记录 total、snapshot、layout 和 reveal 各阶段耗时；激活会记录 SkyLight / 回退路径耗时。以上为本机测量，不构成对所有 macOS 27 环境的保证。

## 10. 签名与权限

辅助功能用于拦截 `⌘Tab` 和 AX 提升窗口；屏幕录制用于缩略图；输入监控是可选的补充授权。没有屏幕录制权限时切换仍可用，只是全部显示应用图标占位。

TCC 把权限绑定到签名的 **designated requirement**：

- ad-hoc 签名 `codesign -s -` 没有证书，requirement 是代码哈希（cdhash）；每次构建都变，所以每次更新都像新应用，需要重新授权。
- `Scripts/setup-signing.sh` 在本机创建一次自签名身份 **NeoHyperSwitch Local Signing**，放在独立钥匙串 `~/Library/Application Support/NeoHyperSwitch/Signing/signing.keychain-db`；随机密码写在同目录 `keychain-password`（mode 600）。钥匙串不加入搜索列表，证书也不写入系统信任设置，构建时无密码弹窗。
- `build.sh` 的签名顺序：提供了 `SIGN_IDENTITY` 就用它；否则调用 `setup-signing.sh` 并用本地身份；脚本失败或 `ADHOC=1` 时退回 ad-hoc 并打印警告。签名带 `--identifier`（bundle ID），构建后 `codesign --verify --strict` 并打印 designated requirement。
- designated requirement 变成 `identifier "io.github.kumiko42.neohyperswitch" and certificate leaf = H"…"`，跨构建一致；安装后授权一次，后续更新保留权限。删除签名目录会生成新证书，需要再授权一次。
- `./build.sh --install` / `make install` 先退出正在运行的应用，再用 `rsync -a --delete` 原地替换 `/Applications/NeoHyperSwitch.app` 并重新启动，避免路径变化影响 TCC 和登录项。
- 分发到其他 Mac 应使用 Developer ID 证书并公证；当前构建没有做公证。

从 HyperSwitch NG 1.x 升级时，bundle ID、应用名和签名身份都已变化，旧授权不会沿用；需要删除旧 `HyperSwitch.app` 并重新授权一次。旧 `com.hyperswitch.ng` 偏好会导入一次。

## 11. 目录结构

```text
Sources/NeoHyperSwitch/
  App/
    main.swift                 创建 NSApplication / AppDelegate，设置 .accessory
    AppDelegate.swift          装配服务、菜单栏、URL、登录项、诊断分流、reopen
    AppSettings.swift          UserDefaults 默认值、旧域迁移、恢复默认
    ProjectPage.swift          项目主页、反馈、下载页的链接（用浏览器打开）
    SelfTest.swift             --self-test / --switch-test / --ui-test 诊断
  Ordering/
    FocusTracker.swift         接收系统事件，维护窗口使用顺序
    FocusHistory.swift         窗口焦点历史（纯逻辑，有单元测试）
    WindowOrdering.swift       排序方式、当前窗口、快速切换目标（纯逻辑，有单元测试）
    RecencyList.swift          有上限、不重复的最近使用列表
  Switcher/
    SwitcherController.swift   pending → visible 状态机、键盘、提交
    WindowSearch.swift         打字查找：首字母、拼音、匹配次序（纯逻辑，有单元测试）
    ScreenLocator.swift        选择屏幕、Cocoa → Quartz 坐标
    SwitcherPanel.swift        非激活面板、prepare / reveal / hide
    SwitcherView.swift         自动换行网格、整行滚动、40ms 悬停轮询
    WindowCardView.swift       预览 + 标题、选中样式、应用图标占位
  System/
    HotKeyTap.swift            CGEventTap 线程、快捷键匹配、事件排队
    KeyboardLayout.swift       按键 → 字母，与输入法无关
    SecureInputHotKeys.swift   Secure Input 期间的 Carbon 热键兜底、symbolic hotkey 开关
    WindowEnumerator.swift     WindowQuery；列表 → 过滤 → 次序
    WindowServer.swift         CGWindowList 的类型化包装
    WindowFilter.swift         哪些窗口值得切换；最小化和透明覆盖窗口的识别
    RunningApplications.swift  按 PID 缓存 NSRunningApplication
    FocusedWindowObserver.swift  AX 监听前台应用的焦点窗口
    AXWindow.swift             AX 属性读取、AX 窗口 → CGWindowID
    WindowActivator.swift      AX 匹配、取消最小化、SkyLight / 公开回退
    SkyLight.swift             dlsym 私有 API：窗口前置、窗口标记（WindowFlags）
    ProcessPriority.swift      进程级 / 会话级 activity
    ThumbnailService.swift     ScreenCaptureKit 抓图、缓存、超时
    AppIconCache.swift         应用图标缓存；辅助进程取所属应用的图标
    Permissions.swift          权限预检、请求、打开系统设置
    Diagnostics.swift          OSLog、滚动文件日志、崩溃日志
  Localization/
    Localization.swift         AppLanguage、tr()：按界面语言查 Resources/*.lproj
  Models/
    WindowInfo.swift           一个可切换的窗口
    KeyEventData.swift         跨线程传递的按键
  UI/
    PreferencesWindowController.swift  工具栏式设置窗口、页面尺寸切换
    Preferences/
      PreferencesContentController.swift  页面基类、控件绑定
      GeneralPreferencesPane.swift        登录项、快捷键、显示延迟、屏幕、图标
      WindowsPreferencesPane.swift        次序 / Space / 屏幕 / Mission Control / 排除应用
      AppearancePreferencesPane.swift     尺寸、质量、主题、动画、大图标
      PermissionsPreferencesPane.swift    权限状态、Open Settings…、Recheck
      AboutPreferencesPane.swift          版本、链接、恢复默认
    StatusBarController.swift   菜单栏菜单、权限状态、登录项
    StatusBarIcon.swift         自绘模板图标
    OnboardingWindowController.swift  权限引导、Recheck、Relaunch
    WindowPresenter.swift       在当前 Space 置前本应用窗口
Scripts/
  make-icon.swift               生成 Resources/NeoHyperSwitch.icns
  setup-signing.sh              创建 / 解锁本地签名身份
  import-release-certificate.sh 自动构建时导入发布证书
  release-notes.sh              从更新日志生成发布说明
Tests/NeoHyperSwitchTests/      窗口次序、预览布局、界面翻译的单元测试（Swift Testing）
Resources/*.lproj               简体中文和日文界面文字，英文原文作为键
.github/workflows/build.yml     自动测试、打包、发布
Resources/Info.plist            bundle ID、LSUIElement、NSAppSleepDisabled、URL scheme
build.sh                        构建、签名、可选安装到 /Applications
Makefile                        build / run / install / icon / debug / test / self-test / switch-test / clean
docs/                           使用说明、开发说明、架构（本文）、更新日志、演示动画
```

## 修改时注意

- 不要在 `WindowEnumerator.snapshot` 里加入 Accessibility 或 ScreenCaptureKit 调用；打开路径必须保持同步。
- 改动次序逻辑先改 `Ordering/` 的单元测试（`make test`），再用 `make switch-test` 在真实窗口上确认：`NSWorkspace`、`CGWindowList` 和 AX 的到达先后只有真机能验证。
- 保持 pending → visible 两阶段：准备面板时不要 `orderFront`，否则快速 `⌘Tab` 会重新出现闪烁。
- 网格保持固定卡片宽度、先换行后整行滚动、跟随选择；不要引入分页、页码或常驻搜索框。
- hover 修改继续走 40ms 指针轮询和移动阈值，并保留 `isPanelVisible` 守卫。
- 新缩略图抓取继续走 `stateQueue`、4 并发、5/2 秒超时和 token 校验，不要绕过。
- 单窗口错误不要升级为全局失败；保留其他窗口的抓取。
- 激活路径优先 SkyLight，但任何私有符号都必须允许失败并回退，不能把快路径写成唯一路径。
- 改 bundle ID 会同时影响 TCC 记录、UserDefaults 域、URL scheme、日志目录和签名 requirement，需同步更新文档与脚本。
