# macOS 26/27 兼容性笔记（HyperSwitch / Cmd+Tab 窗口切换器）

验证环境：macOS 27.0.1（26A434）、Command Line Tools SDK 27.0、Swift 6.4。本文把「本机实测」「SDK 头文件」「官方文档」「社区报告」分开标注；没有标注的推断都按不确定处理。

## 结论

1. **这套技术栈在 macOS 27 上没有“必须换框架”的移除**。本仓库用 SDK 27 / Swift 6.4 `swift build` 通过；`CGWindowListCopyWindowInfo`、`CGEventTapCreate`、`SCScreenshotManager.captureImage`、`AXUIElementSetMessagingTimeout`、`NSPanel.nonactivatingPanel`、`SMAppService.mainApp` 都还在，且未被标记弃用。
2. **Cmd+Tab 只靠 CGEventTap 不够稳**。官方从未提供“替换系统 Cmd+Tab”的公开 API；社区里能长期工作的实现都同时做两件事：关闭 symbolic hotkey 1/2（Cmd+Tab / Cmd+Shift+Tab），再用 event tap 或 Carbon hotkey 接管。27.0.1 上 `CGSSetSymbolicHotKeyEnabled` 仍存在，`CGSGetSymbolicHotKeyEnabled` 已不存在（与 26.x 的报告一致）。
3. **Secure Event Input 是硬伤**。密码框、KeePassXC、1Password 等持有 Secure Input 时，macOS 不把 keyDown 交给任何 event tap（Apple TN2150）。此时必须靠 `RegisterEventHotKey` 兜底；它不受 Secure Input 影响，但要求先关掉系统 Cmd+Tab。
4. **ScreenCaptureKit 是唯一公开可行的缩略图路径**。`CGWindowListCreateImage` / `CGWindowListCreateImageFromArray` 在 macOS 15 起 obsolete，macOS 26 起运行时符号已移除；`CGDisplayCreateImageForRect` 也被确认移除。`SCScreenshotManager` 旧接口在 27 SDK 里没有弃用，26 新增的 `SCScreenshotConfiguration` 是可选升级，不是必改。
5. **Accessibility 的坑最大，不在 API 存在与否，而在可见范围**。从 macOS 14 起，`kAXWindowsAttribute` 通常只返回当前 Space / 当前 Stage 的窗口；其他 Space、Stage Manager 的 off-stage 窗口经常返回 0 个 AXWindow。`kAXRaiseAction` 只能在本 app 内抬窗，不能跨 Space，也不保证激活 app。CGWindowList 能看到这些窗口，但点下去往往只能激活 app，不能精确切到那个窗口。
6. **NSPanel 的现有配置是对的**。borderless + `.nonactivatingPanel` + `.popUpMenu` + `canJoinAllSpaces/fullScreenAuxiliary/stationary` + `hidesOnDeactivate = false` + `orderFrontRegardless()`，在 macOS 26 的实测里是覆盖其他 app 全屏 Space 的必要条件；macOS 27 的 Mission Control 还额外要求 `.stationary`。
7. **macOS 27 的 TCC 有回归**：只调用 `SCShareableContent` 可能不会把 app 加进“屏幕与系统音频录制”列表。社区修复是先 `NSApp.activate()`，再调用 `CGRequestScreenCaptureAccess()`，必要时让用户手动点 “+”。Sequoia 起的月度重授权提示在 26 仍然存在（按钮文案变成 “Allow / Open System Settings”），27 没有看到取消的证据。
8. **最大不确定性**：27 上 Cmd+Tab 拦截、27 的 TCC 弹窗、Stage Manager 多 stage、全屏 panel，目前只有 26.x 的实测或 27 beta 的社区报告。发布前必须按最后一节真机跑一遍。

## API 状态

| API / 能力 | 状态 | 说明 | 依据 |
|---|---|---|---|
| `CGEventTapCreate(.cgSessionEventTap, .defaultTap)` | 可继续使用（风险） | 可收到并尝试吞掉 Cmd+Tab；26.x 实测可行，27 未独立验证。Secure Input 下收不到 keyDown；权限被撤销时盲目 re-enable 可能卡死全系统输入 | SDK 27 头文件；社区 26.x |
| `CGSSetSymbolicHotKeyEnabled(1/2, false)` | 风险（私有 API） | 27.0.1 符号存在；`CGSGetSymbolicHotKeyEnabled` 已消失。退出/崩溃恢复策略必须做 | 本机 `dlsym` 实测；AltTab 源码 |
| Carbon `RegisterEventHotKey` | 可继续使用 | Secure Input 下仍会触发；不能单独压过系统 Cmd+Tab，必须先关 symbolic hotkey | 社区 26.x 实测 |
| `CGWindowListCopyWindowInfo(.optionAll)` | 可继续使用 | 27.0.1 正常返回 441 个窗口；未弃用。窗口标题仍受 Screen Recording 权限限制 | 本机实测；SDK 27 头文件 |
| `CGWindowListCreateImage` / `CGWindowListCreateImageFromArray` | 需替换 | macOS 15 起 `SCREEN_CAPTURE_OBSOLETE`，26 起运行时没有符号 | SDK 27 头文件；社区 |
| `CGDisplayCreateImage` / `CGDisplayCreateImageForRect` | 需替换 | 15 起 obsolete；26 上 `ForRect` 的运行时符号已确认消失，不要再依赖 | SDK 27；社区 26.x |
| `SCScreenshotManager.captureImage(contentFilter:configuration:)` | 可继续使用 | 27 SDK 未标弃用；26 起另有 `captureScreenshot(...)` + `SCScreenshotConfiguration` | SDK 27 头文件 |
| `SCShareableContent.getShareableContentExcludingDesktopWindows(false, false)` | 可继续使用 | `onScreenWindowsOnly: false` 能枚举离屏/最小化窗口；但“能枚举”不等于“能截图” | SDK 27；WWDC22 |
| `SCContentFilter(desktopIndependentWindow:)` | 可继续使用（风险） | 能抓被遮挡、离屏的普通窗口；屏幕外的菜单栏项会 `-3811/-3812`，Stage Manager off-stage 不保证 | 社区 26.x |
| `CGPreflight/RequestScreenCaptureAccess` | 可继续使用 | 27 上要主动 `Request` 才会进列表；26+ 仍有周期性重授权 | SDK 27；社区 26/27 |
| `AXUIElementSetMessagingTimeout` | 可继续使用 | 27.0.1 实测返回 `.success`；建议每个 app element 设 0.25–0.5 秒 | 本机实测 |
| `_AXUIElementGetWindow` | 风险（私有） | 27.0.1 存在；方向是 AX→CGWindowID，不能拿 CGWindowID 反查 AX | 本机 `dlsym`；社区 |
| `kAXRaiseAction` | 可继续使用（局限） | 只在本 app 内抬窗；不保证激活 app，也不跨 Space | Apple 头文件；社区 |
| `kAXWindowsAttribute` | 风险 | macOS 14+ 常只给当前 Space；Stage Manager off-stage 返回 0 | 社区多来源 26.x |
| `NSPanel` + `.nonactivatingPanel` | 可继续使用 | 26.6.2 实测覆盖其他 app 全屏必需；27 还要 `.stationary` 防 Mission Control 隐藏 | 社区 26.6.2 / 27 |
| `SMAppService.mainApp` | 可继续使用（风险） | 26.6.2 上 ad-hoc 签名、放 `~/Apps` 也能用；27 未验证。必须是 `.app` bundle | Apple 文档；社区 26.6.2 |
| `NSRunningApplication.activate(options:)` | 可继续使用（局限） | macOS 14+ 只是“建议”，不保证跨 Space；`.activateIgnoringOtherApps` 已无效 | SDK 27 头文件；社区 |

## 具体建议

### 1. Cmd+Tab：三条腿一起用

- 当前 `HotKeyTap.start()` 只安装 session tap，没有关 symbolic hotkey。这是首要改动：社区里能长期工作的实现都会先关 1/2，否则 26/27 上很可能仍会看到原生切换器，或者两者抢键。
- 启动时关闭 symbolic hotkey **1（Cmd+Tab）和 2（Cmd+Shift+Tab）**；`applicationWillTerminate`、SIGTERM/SIGINT、`atexit` 都要恢复。被 SIGKILL 或崩溃时状态留在 WindowServer 内存里，不会写盘，注销/重启即恢复；但用户会暂时没有 Cmd+Tab，UI 要提供“Restore System Cmd+Tab”。
- 保留现有 session tap 作为主路径，回调仍然只做“读 keycode + 丢主线程”，不要在 tap 里枚举窗口或调 AX。
- 公开的全局热键 API 没有新增：macOS 26/27 没有能覆盖 Cmd+Tab 的新框架。`RegisterEventHotKey`（Carbon）仍是可用的公开路径，`KeyboardShortcuts` 这类库底层也还是它；它不能单独压过系统 Cmd+Tab，但适合做 Secure Input 兜底。
- Secure Input 兜底：检测 `IsSecureEventInputEnabled()`（Carbon）或收到 `kCGEventTapDisabledByUserInput` 时，临时用 `RegisterEventHotKey(kVK_Tab, cmdKey, ...)` + 第二个 `cmdKey|shiftKey` 触发；面板打开后的方向键/搜索仍走 tap，密码框场景只保证“能开、能 Tab 步进、松 Cmd 提交”。
- 不要在 `tapDisabledByUserInput` 上无条件 `CGEvent.tapEnable`。macOS 26 有“撤销 Accessibility 时 active tap 卡死全系统输入”的已知案例。正确做法：后台线程轮询 `AXIsProcessTrusted()`，一旦为 false 就 `CGEventTapEnable(false)` + `CFMachPortInvalidate`，不要反复 re-arm。
- `Permissions.eventTapLikelyWorks` 现在写的是 `accessibility || inputMonitoring`，这不对：listen-only 才主要看 Input Monitoring；能吞事件的 `.defaultTap` 需要 Accessibility。建议改成 `accessibility`。

### 2. 缩略图与屏幕录制权限

- 枚举继续用 CGWindowList（快、不阻塞）；SCK 只用来把 `CGWindowID` 映射到 `SCWindow` 并截图。
- 最小化窗口：ScreenCaptureKit 对最小化窗口会暂停/失败。不要重试到死；`isOnScreen == false` 且 AX 显示 minimized 时直接显示 app icon + 标题。
- Stage Manager：off-stage 窗口的截图在 26 上有空白/错位报告（AltTab 走的是 CGSHW 私有路径，不是 SCK）；SCK 也不保证，统一回退到 icon，不要显示黑图。当前 `ThumbnailService` 对最小化窗口会等 5 秒超时才回退，建议先用 `isOnScreen` + AX `kAXMinimized` 判断，直接走 icon，减少无谓等待。
- macOS 26 的 `SCScreenshotConfiguration` 可以按需用（HDR、`ignoreShadows`、`fileURL`），但旧 `captureImage` 没弃用，暂时不值得为它改架构。
- SCK 没有新增 entitlement；不需要 `com.apple.developer.*` 之类的屏幕捕获 entitlement，沙盒 app 也走同一套 TCC。真正要处理的只有 TCC 列表、授权后重启、以及 26+ 的周期性重授权。
- TCC 请求顺序（27 尤其重要）：`NSApp.activate()` → `CGRequestScreenCaptureAccess()` → 再 `SCShareableContent`。LSUIElement app 不激活就可能不弹窗、不进列表。（社区 26/27）
- `Resources/Info.plist` 目前没有 `NSScreenCaptureUsageDescription`。Apple 的 SCK 文档建议加；TCC 实际不一定读它，但加上无害。
- 授权后通常要**完全退出再启动**，SCK 才会在当前进程生效；UI 要明确提示重启，不要只轮询。

### 3. 激活窗口：接受“同 Space 精确、跨 Space 降级”

- 同 Space：`NSRunningApplication.activate()` → `kAXRaiseAction` → 对窗口设 `kAXMainAttribute`/`kAXFocusedAttribute`。不要依赖给 app element 设 `kAXFocusedWindowAttribute`，不少 app 不支持或只读。当前 `WindowActivator` 最后一步正是设 app 的 `kAXFocusedWindow`，建议改掉。
- 跨 Space / 全屏：公开 API 做不到“精确到窗口”。两条路：
  1. 降级为 `activate()`，只保证切到 app（用户能接受就最稳）。
  2. 用私有 `_SLPSSetFrontProcessWithOptions(&psn, windowID, 0x200)` + `SLPSPostEventRecordTo` 的合成 mouse-down，再 `kAXRaiseAction`。27.0.1 上这两个符号都在；这是 AltTab/yabai 的成熟路径，但没有官方保证。
- macOS 27 的 Mission Control 已从 Dock 移到 `com.apple.WindowManager`，AX 树结构变了，而且社区实测合成鼠标点击会被忽略。不要用“点 Mission Control 缩略图”来切 Space；用 SLPS 或直接 `activate()`。（社区 27 实测）
- `_AXUIElementGetWindow` 只解决“AX 元素→窗口号”。当 `kAXWindowsAttribute` 为空（其他 Space、Stage Manager off-stage），title/frame 回退也无从匹配。此时要么隐藏这些窗口，要么用私有 `_AXUIElementCreateWithRemoteToken` 暴力枚举（AltTab 模式，27.0.1 符号存在），不建议作为第一版。
- AX 调用全部离开主线程，按 app 限并发，单 app 0.25–0.5 秒超时；一个卡死的 Electron app 不能拖住整个切换器。

### 4. 面板：现有配置基本不用改

- 保持 `NSPanel` + `[.borderless, .nonactivatingPanel]`、`canBecomeKey/canBecomeMain = false`、`hidesOnDeactivate = false`、`orderFrontRegardless()`。
- 不要 `NSApp.activate()`、不要 `makeKeyAndOrderFront()`：会把当前全屏 app 踢出它的 Space。
- `level = .popUpMenu`（101）够用；26 的社区实测表明关键不是 level，而是 `.nonactivatingPanel`。`.screenSaver`（1000）也能用，但会盖菜单栏，没必要。
- `.stationary` 在 27 要保留：Mission Control 会隐藏所有没有 `.stationary` 的窗口，跟 level 无关。（社区 27 A/B 实测）
- 多显示器用鼠标所在屏的 `NSScreen` 定 frame；LSUIElement app 的 `NSScreen.main` 不一定是用户正在看的屏。

### 5. 登录项

- 只在 `/Applications` 或 `~/Applications` 下允许注册；dev build 在 `dist/` 时禁用开关，避免登录项指到构建目录。
- 读 `SMAppService.mainApp.status` 作为唯一真相；`.requiresApproval` 时调用 `SMAppService.openSystemSettingsLoginItems()`。
- ad-hoc 签名在 26.6.2 的社区实测里可用，也扛得住移动目录和重建；但每次重建 cdhash 变了，Accessibility/Screen Recording 往往要重新授权。登录项本身通常保留。
- 对外分发仍然要 Developer ID + notarization；ad-hoc 只适合本机/内测。

### 6. 编译层面

- 本仓库 `swift build`（SDK 27.0 / Swift 6.4）通过，没有 deprecation 阻断；Package 仍是 Swift 5 language mode，暂无 Swift 6 并发报错。
- 如果以后把 deployment target 提到 15+，`CGWindowListCreateImage` 会直接编译失败（不是 warning）；任何旧 fallback 都要先删掉。
- `NSRunningApplication.activate(options: .activateIgnoringOtherApps)` 在 14 起无效，编译可能只给 warning；不要用它“加强”激活。
- AppKit 27 的 linked-on 行为变化里，和本项目最相关的是：菜单项 symbol image 默认隐藏（状态栏菜单若用 SF Symbol 要设 `preferredImageVisibility`）；titlebar accessory 允许画到 bounds 外；`NSGestureRecognizer.location(in:)` 子类必须 override。
- ScreenCaptureKit 27 只加 API、不弃用旧 API；`SCStreamConfiguration` 新增 `microphoneEnabled` 等，和缩略图无关。
- 若切 Swift 6 严格并发：`AXUIElement`、`CGEvent`、`CFMachPort` 都不是 `Sendable`，保持 tap 回调在专用线程、AX 在单一队列/actor 上，不要往 `@MainActor` 直接传。

## 不确定的地方

- macOS 27 正式版上“session tap 吞 Cmd+Tab”是否 100% 稳定：只有 26.x 的实测和 27 beta 的间接证据；27.0.1 的符号存在不等于行为不变。
- 27 的 TCC 列表回归是 beta/社区结论，Apple 没有发文档；不同签名方式、不同安装路径可能表现不同。
- Stage Manager 多 stage 下切换器能否稳定显示：AltTab #6076 的评论里仍有 27.2 多 stage 不弹面板的报告，和本项目的 panel 实现不同，但风险同类。
- SMAppService 在 27 上对 ad-hoc、非 `/Applications` 的行为没有官方说明，也没有看到 27 的实测。

## 测试清单

- [ ] 干净用户下首次启动：Accessibility 弹窗出现，授权后无需重启即可拦截 Cmd+Tab。
- [ ] 屏幕录制：app 出现在“屏幕与系统音频录制”列表；不出现时 “+” 手动添加后能截图。
- [ ] 授权屏幕录制后不重启 vs 重启，缩略图行为是否符合预期。
- [ ] 原生 Cmd+Tab 是否完全不出现；Cmd+Shift+Tab 是否反向。
- [ ] Secure Input：在 KeePassXC/1Password 密码框、Terminal“安全键盘输入”下按 Cmd+Tab，面板仍能打开并提交。
- [ ] 退出 app、SIGTERM、强制退出后，原生 Cmd+Tab 是否恢复；崩溃后注销是否恢复。
- [ ] 撤销 Accessibility：系统输入不冻结，app 能检测到并停用 tap。
- [ ] 两个 Space、两个全屏 app、Stage Manager 单 stage / 多 stage 下，窗口列表和激活是否正确。
- [ ] 最小化窗口：显示 icon 而不是黑图；选择后能还原。
- [ ] 其他 app 全屏时面板是否覆盖在全屏 Space 上，且不把全屏 app 踢出 Space。
- [ ] Mission Control 打开时面板是否仍可见（`.stationary`）。
- [ ] 多显示器：面板出现在鼠标所在屏；切换后目标窗口在正确屏幕。
- [ ] 登录项：从 `/Applications` 注册、重启、移动目录、重建后状态是否正确。
- [ ] 27.0.1 与 26.6.x 各跑一遍；记录 build 号和是否 Stage Manager。

## 来源

官方 / SDK：

- ScreenCaptureKit 文档：https://developer.apple.com/documentation/screencapturekit
- SCScreenshotManager：https://developer.apple.com/documentation/screencapturekit/scscreenshotmanager
- SMAppService：https://developer.apple.com/documentation/servicemanagement/smappservice
- AXUIElementSetMessagingTimeout：https://developer.apple.com/documentation/applicationservices/1459345-axuielementsetmessagingtimeout
- kAXRaiseAction：https://developer.apple.com/documentation/applicationservices/kaxraiseaction
- TN2150（Secure Event Input）：https://developer.apple.com/library/archive/technotes/tn2150/_index.html
- macOS 27 Release Notes：https://developer.apple.com/documentation/macos-release-notes/macos-27-release-notes
- macOS 26 ScreenCaptureKit API diff：https://sdkdiffs.furnacecreek.org/macos-26.0/ScreenCaptureKit.html
- AppKit 27 API diff：https://miniswift.run/whats-new/appkit/

社区（26.x / 27 beta，按可信度使用）：

- AltTab 的 Cmd+Tab / symbolic hotkey 实现：https://github.com/lwouis/alt-tab-macos
- AltTab #6076（27 的 WindowManager layer-19 误判）：https://github.com/lwouis/alt-tab-macos/issues/6076
- AltTab #5490（Stage Manager 缩略图）：https://github.com/lwouis/alt-tab-macos/issues/5490
- AltTab #447（跨 Space AX 限制）：https://github.com/lwouis/alt-tab-macos/issues/447
- Cmd-Tab（26.5 实测 symbolic hotkey + tap）：https://github.com/kdbaustert/Cmd-Tab
- BetterCmdTab #7（Secure Input + Carbon hotkey）：https://github.com/rokartur/BetterCmdTab/issues/7
- Thaw 的 SCK offscreen 说明：https://github.com/thaw-app/Thaw/blob/2db65360/Thaw/Utilities/ScreenCapture.swift
- 27 上 SCK/TCC 未进列表的修复：https://github.com/thaw-app/Thaw/commit/9b4ecb74048562b1bff47ae408528c1a366b923a
- Glace PR #3（27 屏幕录制手动添加）：https://github.com/scorpion7slayer/Glace/pull/3
- Cua #3458（off-Space AX 0 窗口，27 复测）：https://github.com/trycua/cua/issues/3458
- Cua #870（26 需要 app bundle 才有 TCC 条目）：https://github.com/trycua/cua/issues/870
- NSPanel 覆盖其他 app 全屏（26 实测）：https://developer.apple.com/forums/thread/826308
- NSPanel 26.6.2 对照实验：https://www.ultravires.me/back-end/macos-window-above-fullscreen
- SMAppService ad-hoc / 非 /Applications 实测（26.6.2）：https://dullylabs.com/notes/launch-at-login-ad-hoc-signed-macos-apps/
- 27 Mission Control 的 WindowManager 变化：https://github.com/mogenson/PaperWM.spoon/issues/173
