# HyperSwitch 代码审查（UI 重设计后）

> 2.0.0 注：本文写于改名和目录重组之前，文中 `Sources/HyperSwitch/Services/…`、`UI/SwitcherController.swift` 等路径现在分别位于 `Sources/NeoHyperSwitch/System/` 和 `Sources/NeoHyperSwitch/Switcher/`。

> 说明：这是审查时的快照。后续提交已修复以下高优先级问题：AX 激活移到专用队列、缩略图超时 10 秒后释放槽位、内容列表缺失窗口强制刷新、多屏 Quartz/Cocoa 坐标转换、滚轮/键盘导航重置 hover gate、opening 期间按键排队、prefetch 取消、`sharingType = .none` 隐私、崩溃日志队列自锁、长标题 tooltip。Secure Input 的 Carbon 兜底也已在后续版本加入。仍然保留的限制（App Switcher 旧模式、全尺寸 hover 预览等）见[已知限制](TROUBLESHOOTING.md#已知限制)。

审查范围：`Sources/HyperSwitch` 全部 Swift 文件，重点看并发、事件 tap、面板显示、窗口排序、缩略图流水线和卡片布局。没有修改源码。审查快照下 `swift build` 通过（仅 CommandLineTools 搜索路径警告）。

## 结论

没有发现必现的崩溃或死锁，但还剩两个会直接破坏核心体验的问题：缩略图抓取超时后会永久占住并发槽；多屏窗口过滤把 `NSScreen`（Cocoa 左下原点）和 `CGWindowList`（Quartz 左上原点）的坐标直接比较。UI 侧最明显的是滚轮翻页后 hover 抢选择，以及事件 tap 在 `opening` 窗口静默吞键。system symbolic hotkey / Secure Input 仍是已知限制，代码没有兜底。

本轮已确认修好的：淡出重开竞态、`sharingType`、崩溃日志 `queue.sync`、新窗口 content 刷新、`NSScreen` 后台读取、`.tapDisabledByTimeout` 权限检查、restart 双启动、键盘导航后的 hover gate、跨屏外部点击、卡片 tooltip。

## 问题列表（按严重度）

1. **[P1] 缩略图抓取超时只“保留槽位”，不释放 token/inFlight，累计 4 次后所有缩略图停止。**
   `Services/ThumbnailService.swift:299-305` 的超时闭包只 `timedOutCaptures += 1` 并记录日志，不会调用 `finishCaptureLocked`；真正释放 `activeCaptures`、`inFlight`、`captureTokens` 的只有 `:325-350`。如果 ScreenCaptureKit 回调永远不来（最小化、WindowServer 异常、屏幕锁定都出现过），槽位永久占用，`inFlight` 里的窗口以后也不会再入队；4 个这样的窗口就把 `maxConcurrentCaptures = 4` 全部占满。`beginInteractiveSession` 也不会清理这些状态。
   修复：超时后必须走一次带 token 的失败结算（释放槽位、清 `inFlight`、让旧 token 失效），再按退避重试；如果确实想保留“迟到帧”，给迟到帧单独一个宽限窗口，但不能无限占住并发槽。

2. **[P1] 多屏窗口过滤的坐标系混用，垂直排列/不同高度屏幕上会过滤掉正确窗口。**
   `Services/WindowEnumerator.swift:70-72` 用 `bounds.intersects(screenFrame)` 过滤；`bounds` 来自 `CGWindowList`，是 Quartz 屏幕坐标（主屏左上角为原点、y 向下），`screenFrame` 来自 `NSScreen.frame`（Cocoa 左下角为原点、y 向上），`UI/SwitcherController.swift:79` 和 `:228` 直接传入 `screen.frame`。主屏或同高并排屏可能碰巧相交，但屏幕在主屏上方/下方、或高度不同时，比较结果会错误，最终 `snapshot` 为空，Cmd+Tab 只 beep 且吞掉原快捷键。
   修复：先把 `NSScreen.frame` 转成 Quartz 坐标（例如用 `CGDisplayBounds`，或以主屏 `maxY` 做 y 翻折），再和 `kCGWindowBounds` 比较；单测覆盖屏幕在主屏下方和上方两种布局。

3. **[P1/已知限制，不确定] 没有关闭系统 Cmd+Tab symbolic hotkey，Secure Input 也没有兜底。**
   `Services/HotKeyTap.swift:59-121` 只安装 `.cgSessionEventTap`，没有 `CGSSetSymbolicHotKeyEnabled`，也没有 Carbon `RegisterEventHotKey`；`docs/ARCHITECTURE.md:55` 明确写着“有意不关闭系统 symbolic hotkey”，`docs/MACOS27-NOTES.md:42-46` 则把它列为首要改动。Secure Input 下 event tap 收不到 keyDown，密码框/1Password 等场景可能直接出现原生切换器。代码审查无法确认 26/27 上 tap 是否总能先吞掉 Cmd+Tab，标记不确定。
   修复：真机验证；若要真正替代系统快捷键，启动时关闭 symbolic hotkey 1/2，并在退出、SIGTERM/SIGINT 时恢复；Secure Input 用 Carbon 热键兜底。此方案涉及私有 API 和系统状态恢复，需要单独评审。

4. **[P2] 滚轮翻页后 hover 会抢走滚轮选择。**
   `UI/SwitcherView.swift:310-320` 的 `scrollWheel` 直接 `onSelect?(newIndex)`，没有重置 hover gate 或 `lastHoveredIndex`；键盘路径已经在 `selectFromKeyboard`（`:172-179`）里重置，但滚轮没有。`visibleStart` 在页边界滚动后，指针下卡片的 `index` 已经变化；`hoverSelectionEnabled` 仍为 true，指针稍微移动就会触发 `onSelect`，把滚轮刚选中的卡片覆盖掉。
   修复：滚轮也走 `selectFromKeyboard`（或专门的重置函数），至少重设 `lastHoveredIndex = -1`、`hoverGateLocation = NSEvent.mouseLocation`；如果产品希望滚轮后继续保持 hover，则只在指针进入另一张卡片时选中。

5. **[P2] `opening` 窗口只吞键不转发，快速连按 Tab/输入字符会丢事件。**
   `Services/HotKeyTap.swift:196-254`：`interactive = open || opening`，但在 `opening` 期间 `open == false`，keyDown 被 `recordConsumedKey` 后直接 `return nil`，不会调用 `onCmdTab` 或 `onKeyDown`；`beginOpening` 的兜底窗口长达 0.6 秒（`:289-304`）。面板打开通常只要几毫秒，但窗口很多或主线程忙时，第二次 Tab、Escape 或搜索字母会被静默吞掉。
   修复：`opening` 期间把事件缓存到一个小队列，`setSwitcherOpen(true)` 时按顺序重放；或者至少把第二个 Tab 的 `onCmdTab` 先转发给 controller（controller 的 `isOpen` guard 会处理尚未打开的情况）。

6. **[P2] 提交后的延迟 prefetch 可能在新面板打开时运行，覆盖当前交互 session 的缩略图请求。**
   `UI/SwitcherController.swift:73-100` 在每次 commit 后 1.2 秒调度 `prefetchPreviews`；`show`（`:213-304`）没有取消 `prefetchWorkItem`，`prefetchPreviews`（`:73-91`）也没有 `isOpen` guard。用户切换后 1.2 秒内再次 Cmd+Tab，旧 prefetch 会调用 `thumbnailService.prepare`，把 `requestedWindows` 换成 includeOffscreen=false 的列表，并占用抓取槽；当前面板如果是 includeOtherScreens/includeOffscreen 模式，部分窗口的缩略图会被推迟或丢失。
   修复：`show` 开始时 `prefetchWorkItem?.cancel()`；`prefetchPreviews` 开头 `guard !isOpen`；`ThumbnailService` 增加 interactive 标记，`prepare` 在交互期间不覆盖当前请求。

7. **[P2] 空窗口列表只 beep，Cmd+Tab 已经被 tap 吞掉，用户没有 fallback。**
   `UI/SwitcherController.swift:241-247` 空列表时 beep 并 `onVisibilityChanged(false)`；`Services/HotKeyTap.swift:204-218` 已经把 Cmd+Tab 吞掉。枚举异常、多屏坐标 bug 或全部窗口被排除时，原生切换器也不会出现。另外 `selectedScreen()` 为 nil 时 `show` 在 `:218-221` 直接 return，不会清掉 tap 的 `opening` 状态，0.6 秒内的按键会被静默吞掉。
   修复：至少显示错误面板/系统通知；`selectedScreen` 失败时也调用 `onVisibilityChanged(false)`；若要在无法打开时放行系统快捷键，需要在 tap 侧预检或重新投递事件，不能在已经吞掉后简单返回。

8. **[P2/设计风险] 默认开启的当前应用热键 Cmd+` 会全局覆盖系统/应用的 next-window 快捷键。**
   `Services/HotKeyTap.swift:219-232` + `HotKeyConfiguration` 默认 `currentAppEnabled = true`、`currentAppKeyCode = 50`；`AppSettings.swift:109-111` 也默认 true。很多 macOS 应用把 Cmd+` 作为“下一个窗口”，现在会被 HyperSwitch 接管；当前应用只有一个窗口时还会弹出一个单卡片面板。
   修复：默认关闭当前应用热键，或首次启用时提示冲突；至少让 Preferences 能改 keycode（目前只能改修饰键）。

9. **[P2/设计取舍] Cmd+Tab 主路径下静默 type-to-search 实际不可用。**
   `UI/SwitcherController.swift:123-131` 的 `hasCommand` 分支只处理 Tab/Esc，其他键直接 return；而 Cmd+Tab 模式松开 Cmd 就 commit（`:175-179`），所以用户无法在面板里输入字母搜索。`docs/ARCHITECTURE.md:95` 也承认搜索主要靠 `showProgrammatically()`。
   修复：允许 Cmd 按住时的可打印字符进入 `searchBuffer`（先排除已知快捷键），或明确只支持 programmatic 搜索并更新 UI/README。

10. **[P2/不确定] 缺失窗口会触发 content 强刷，遇到永远不在 SCK 列表里的窗口可能周期性重复请求。**
    `Services/ThumbnailService.swift:230-269` 的 `needsContentRefresh` 对任何不在 `contentByWindowID` 的请求窗口都置 true，并用 `lastForcedContentRefresh` 做 1 秒节流。新窗口问题已经修好，但如果某个窗口永远不进 SCK 列表（不可共享窗口、系统窗口），每次 content completion 重新 enqueue 都可能再次强刷；content 请求超过 1 秒时尤其容易循环。
    修复：记录 missing 窗口的失败次数/最后尝试时间，做退避并在 N 次后放弃；不要对每次 content completion 的无变化缺失重复强刷。

11. **[P3/不确定] 离屏空白帧被丢弃，但旧缓存没有移除，UI 仍可能显示旧缩略图而不是 app icon。**
    `Services/ThumbnailService.swift:337-343` 对 `isOffscreen && isNearlyBlank(image)` 不缓存新帧，但也没有 `cache.removeObject`；如果该窗口之前有有效缓存，`cachedImage` 仍会返回旧图，`docs` 里“空白帧回退 app icon”的目标没有完全实现。
    修复：空白离屏帧同时清掉该 windowID 的缓存并按失败通知 UI；如果产品更愿意保留最后一次有效预览，则更新注释/文档。

12. **[P3] `resetAfterPermissionChange` 把 `activeCaptures` 直接清零，旧抓取仍在跑，短时可到 8 个并发。**
    `Services/ThumbnailService.swift:139-150` 清 `inFlight`/`tokens` 并把 `activeCaptures = 0`；旧 4 个回调因为 token 不匹配会直接 return，不会递减计数，新 session 又能立刻启动 4 个。
    修复：给 capture 状态加 generation，reset 只递增 generation，不直接改活跃计数；旧回调按 generation 丢弃，并发限制按 generation 独立计算。

13. **[P3] key-up 归属表在 key-up 丢失时会留下旧记录，之后同一 keyCode 的新 key-up 会被误吞。**
    `Services/HotKeyTap.swift:306-321` 只有 key-up 到达才 `removeValue`；如果某次 key-up 被系统丢弃，`consumedKeyCodes` 会保留该 keyCode。之后非交互状态按下同一个键时不会清理旧记录，它的 key-up 仍会被吞掉，目标应用只收到 key-down。
    修复：非交互的 keyDown 分支在放行前删除该 keyCode 的旧记录；`recordConsumedKey` 的清理按 TTL 和“是否仍按键”一起判断。

14. **[P3] Preferences 的 “Run HyperSwitch in the background” 实际绑定的是登录项，且 `appSwitcherWindowPreviews` 设置没有消费方。**
    `UI/PreferencesWindowController.swift:418,480-484` 用 `launchAtLogin` 控制 “Run in background”；`AppSettings.appSwitcherWindowPreviews`（`AppSettings.swift:255`）只在设置/默认值里出现，没有 UI 或消费方。另外 `showInDock` 和 `showInMenuBar` 可以同时关闭，届时没有菜单栏图标也没有 Dock 图标，只能靠热键/URL 打开设置。
    修复：把登录项标签改成 “Launch at login”，或新增真正的 background 设置；删除未使用的 preview 设置；至少强制保留一个可见入口。

15. **[P3] 应用排序每次打开最多做 64 次 bundle ID 查询，失败的 app 查找也不缓存。**
    `Services/AppOrderTracker.swift:76-83` 对每个持久化 bundle ID 调 `NSRunningApplication.runningApplications(withBundleIdentifier:)`，全部发生在面板打开前的主线程；`Services/WindowEnumerator.swift:47-51` 对 nil 的 PID 查找每次窗口都重试。
    修复：一次取 `NSWorkspace.shared.runningApplications` 建 bundleID→app 映射；`applicationsByPID` 缓存 nil（`[pid_t: NSRunningApplication?]`）。

16. **[P3] 状态栏菜单在 action 中重建整个菜单，可能在 tracking 期间闪烁/状态不一致。**
    `UI/StatusBarController.swift:53-150,187-191` 的 `toggleLaunchAtLoginAction` 调 `refresh()`，`refresh` 直接 `menu.removeAllItems()`；菜单还在 tracking 时重建 item 不理想。
    修复：action 里只更新对应 item 的 state，不在 tracking 中重建整个 menu。

17. **[P3] 长标题已有 tooltip，但卡片仍不显示 app 名，分页也没有页码/总数提示。**
    `UI/WindowCardView.swift:69-71,118-141` 现在给标题加了三行 tooltip，长标题不会撑破布局；但卡片只显示 `displayTitle`（标题为空才回退 app 名），跨应用同名窗口无法区分；`visibleStart` 滚动后没有“还有多少窗口”的提示。`UI/SwitcherView.swift:33-37,252-288` 在 itemWidth=120 或宽屏下可见卡片可能超过预创建的 8 个，首次打开会在主线程补建卡片。
    修复：第二行显示 appName（或选中时显示），bar 右侧加 page indicator；按最大屏幕宽度预创建卡片或懒加载时避免首帧卡顿。

18. **[P3/不确定] `WindowActivator` 的 `NSRunningApplication.activate/unhide` 也被搬到后台串行队列。**
    `Services/WindowActivator.swift:16-34` 用专用队列执行整个 `activateSync`，包括 `application.activate(options:)` 和 `unhide()`（`:42-44,71`）。AX 部分移出主线程是对的，但激活 API 在后台队列上的可靠性没有在代码里验证；如果 macOS 14/26 要求主线程，可能出现“app 收到了 activate 调用但没有切到前台”。
    修复：真机验证；必要时只把 AX 解析留在后台，把 `NSRunningApplication.activate/unhide` 派回主线程，再把 AX 结果用于抬窗。

## 已确认没问题的点

- **`swift build` 通过**；当前审查快照下没有编译错误。
- **淡出关闭/快速重开竞态已修。** `SwitcherPanel` 有 `hideGeneration`，`show` 重置代次（`:35-43`），`hide` 的 completion/fallback 只在代次匹配时 `orderOut`（`:52-70`）；小实验验证直接 `alphaValue = 1` 能恢复。
- **`visibleStart` 和关闭后的图片释放已修。** `beginSession` 重置 `visibleStart`（`SwitcherView.swift:101`），`endSession` 清空 `images`/`windows` 并隐藏卡片（`:117-130`）。
- **`sharingType = .none` 已设置**（`SwitcherPanel.swift:29`），屏幕共享不会捕获切换器面板。
- **崩溃日志不再 `queue.sync`。** `Diagnostics.swift` 的 `writeCrash` 使用独立 `crashLock`，避免在 file-log 队列上自锁。
- **新窗口 missing content 已处理。** `ThumbnailService.enqueueLocked` 会置 `needsContentRefresh` 并强制刷新 content（`:230-269`）；`requestedWindows` 也按 `isOnScreen`/`zIndex` 排序（`:94-98,123-127`）。第 10 条是重复刷新风险，不是“新窗口永久无图”。
- **`NSScreen` 后台读取已修。** `ThumbnailService.setBackingScale` 在主线程算好并异步传给 stateQueue（`:67-71`），`makeConfiguration` 只用 `backingScale`（`:358-360`）。
- **事件 tap 的 permission 检查已统一。** `.tapDisabledByTimeout` 和 `.tapDisabledByUserInput` 都会先检查 `AXIsProcessTrusted()`，不可信时只通知不 re-arm（`HotKeyTap.swift:170-192`）；`restart` 用 `restartGeneration` 合并重复请求（`:145-167`）。
- **键盘导航后的 hover gate 已修。** 阈值提高到 16pt（`SwitcherView.swift:134-139`），`selectFromKeyboard` 重设 gate（`:172-179`），`move`/搜索使用它（`SwitcherController.swift:392-414`）；第 4 条只剩滚轮路径。
- **跨屏外部点击已修。** `SwitcherController.startGlobalClickMonitor` 监听全局 left/right mouse down（`:368-376`），show 时安装、close 时移除；程序化面板不会再因点另一块屏幕而残留。
- **卡片子视图点击会转发到 `WindowCardView.mouseDown`。** 用 AppKit 小实验验证：`NSImageView`/`NSTextField` 的默认 `mouseDown` 会沿 responder chain 到父视图；缩略图、标题和占位图都能触达卡片。
- **`SwitcherPanel.orderFrontRegardless()` 能在 `NSApp.hide(nil)` 后重新显示 accessory app 的面板。** 小实验验证 hide 后新 panel `orderFrontRegardless` 会让 app 取消 hidden。
- **当前调用图没有发现死锁。** `cachedImage` 直接读 NSCache，`setMaxPixelWidth`/`setBackingScale` 异步（`:57-71`）；stateQueue 内部没有 `DispatchQueue.main.sync`。HotKeyTap 的 NSLock 临界区都很短，dispatch/log 前已释放。
- **缩略图 token 校验基本正确。** `finishCaptureLocked` 只在 `captureTokens[windowID] == token` 时释放/缓存（`:325-350`）；离屏空白帧检测 `isNearlyBlank` 存在（`:392-...`）。但超时本身不结算，见第 1 条。
- **AX 解析已移出主线程。** `WindowActivator.activate` 用专用串行队列（`:16-34`），app/window 都设置了 messaging timeout（`:46-52,104-118`），不再阻塞状态栏/事件 tap。
- **CF 桥接比较防御。** `WindowEnumerator` 用 `as?`、`CGRect(dictionaryRepresentation:)` 和 layer/alpha/bounds guard，没有强制解包；`WindowActivator` 的 `dlsym` 签名、`CFGetTypeID` 和 `AXValueGetType` 检查都合理。
- **卡片复用和布局数学没有越界。** 预创建 8 个卡片，`layout` 隐藏多余卡片；每次 `configure` 覆盖 index/windowID/title/thumbnail/selected。动态 itemWidth 120-240 时 1/7/8/20 窗口的 bar 宽度都在屏幕内；长标题会截断，不会撑破卡片。
- **提交/关闭顺序在主线程串行。** `commit` 先 `close` 再按 `activationDelayMS` 异步激活；`isOpen` guard 能挡住 timer 和 flagsChanged 的重复 commit。
- **窗口过滤和 app 排序基本面正确。** 自身 PID、layer 非 0、alpha、过小/过大窗口、`.prohibited` 应用都有过滤；无 bundle ID 时用 PID，MRU 持久化、reset、bundle ID 排除逻辑都能工作。第 2 条是坐标换算，不是过滤条件本身。
- **事件 tap 的 key-up 归属已收窄。** 现在只有 `consumedKeyCodes[keyCode]` 存在才吞 key-up（`:256-263,316-321`），不再像旧版本那样只要面板打开就吞所有 key-up；`onCmdTab`/`onKeyDown`/`onCommandReleased` 都从 tap 线程 dispatch 到 main。
- **面板非激活配置本身正确。** `.borderless + .nonactivatingPanel`、`canBecomeKey/Main = false`、`.popUpMenu`、`canJoinAllSpaces + fullScreenAuxiliary + stationary`、`hidesOnDeactivate = false`、`animationBehavior = .none` 符合这类切换器的常规做法；`cancelOperation` 因 `canBecomeKey = false` 基本不会被调用，Escape 由 tap 处理。

## 测试清单

- [ ] 用 4 个容易卡住的离屏/最小化窗口触发抓取超时；确认槽位会释放、后续窗口仍有缩略图（当前会永久占槽）。
- [ ] 显示器在主屏上方、下方、不同高度三种布局：鼠标移到副屏后 Cmd+Tab；确认窗口列表不空（当前坐标比较会误过滤）。
- [ ] 在 Preferences 开启 Hide animation = Fade，关闭面板后 0.05/0.1/0.2 秒内再次 Cmd+Tab；确认新面板不会被旧 completion orderOut，也不会淡到 0。
- [ ] 启动后 2 秒内新开一个窗口，立即 Cmd+Tab；确认新窗口有缩略图，不是永久 app 图标。
- [ ] 鼠标移动 16pt 后用 Tab/方向键翻页到页边界；再滚动滚轮，确认 hover 不会覆盖滚轮选择；反之，滚轮后移动指针确认选中不会跳回。
- [ ] 快速连按两次 Cmd+Tab（面板打开前第二次 Tab）；确认第二次 Tab 不会丢失。再在 opening 窗口内按 Escape/字母验证。
- [ ] 提交切换后 1.2 秒内再次打开面板；确认旧 prefetch 不会抢占当前缩略图槽或替换当前窗口列表。
- [ ] 菜单栏 programmatic 打开面板后点另一块屏幕；确认面板关闭（现在应已修好）。
- [ ] 屏幕共享/录屏时打开切换器；确认面板不会出现在共享画面里。
- [ ] 在 content 请求进行中切换屏幕录制权限；确认缩略图能恢复，不会长时间空白。
- [ ] 在密码框/1Password/KeePassXC 的 Secure Input 下按 Cmd+Tab；记录是否出现原生切换器，作为 symbolic hotkey/Secure Input 结论的依据。
- [ ] 唤醒机器、切换用户会话、连续两次触发 restart；确认没有双 tap、快捷键仍可用。
- [ ] 在切换器打开时撤销 Accessibility；确认系统键盘不冻结，recheck 后能恢复。
- [ ] 把 all-windows 热键改成 Control/Option，把当前应用热键开关切换；确认匹配正确、Shift 反向正确、不会误吞其他 Control/Option 组合。
- [ ] 当前应用只有一个窗口时按 Cmd+`；确认单卡片面板/无操作是预期行为。
- [ ] 1、7、8、20、40 个窗口，itemWidth 120/176/240，1470/1920/6K 屏，长标题和多个同名窗口；检查截断、分页、卡片补建卡顿和 bar 居中。
- [ ] 同时关闭 Dock 和菜单栏图标，确认仍能通过热键/URL 打开 Preferences，并考虑是否阻止这种配置。
- [ ] 打开含 80 张缩略图的列表并关闭；用 Instruments/内存面板确认 view 不再持有图片。
- [ ] `--self-test` 与 `--ui-test`：报告生成、缩略图样本非全黑、面板截图非空。
- [ ] 其他 app 全屏、两个 Space、Mission Control 打开时；确认面板可见且不会把全屏 app 踢出 Space。
