# HyperSwitch 代码审查（UI 重设计后）

审查范围：`Sources/HyperSwitch` 全部 Swift 文件，重点看并发、事件 tap、面板显示、窗口排序、缩略图流水线和卡片布局。没有修改源码。`swift build` 通过（仅 CommandLineTools 搜索路径警告）。

## 结论

没有发现必现的崩溃或死锁，但有几个会明显影响可用性的高风险点：AX 窗口匹配阻塞主线程、缩略图内容列表的 2 秒缓存会让新窗口整场没有预览、`visibleStart` 跨会话残留会隐藏最前面的窗口、hover 会在键盘翻页后抢选择。事件 tap 还有两个逻辑问题：key-up 抑制范围过大，以及没有关闭系统 Cmd+Tab symbolic hotkey（后者标为不确定，需真机确认）。

## 问题列表（按严重度）

1. **[P1] 激活窗口的 AX 匹配仍在主线程执行，目标应用卡死时会冻结整个切换器。**
   `Services/WindowActivator.swift:49-106,108-138`，调用点 `UI/SwitcherController.swift:351-354`。`_AXUIElementGetWindow` 不可用或未命中时会遍历 `kAXWindowsAttribute`，逐个读 title/position/size；app element 的 0.25 秒超时不一定继承到子窗口，窗口多时是 N×0.75 秒量级，且全在主线程。
   修复：把 AX 解析放到专用串行队列/后台任务，只把结果回主线程；给每个 AXWindow 设 messaging timeout，并给整个 fallback 设总 deadline（例如 300ms）；`_AXUIElementGetWindow` 命中就停止逐窗口匹配。

2. **[P1] 缩略图内容列表缓存与 enqueue 逻辑会让新窗口整场没有预览，并丢失冷启动的屏幕优先顺序。**
   `Services/ThumbnailService.swift:121-128,153-171,188-216`。`ensureContentLocked` 在 content 未超过 2 秒时直接返回；`enqueueLocked` 对不在 `contentByWindowID` 的窗口执行 `pendingIDs.remove` 丢弃，且没有调度刷新。启动 `warmUp` 后 2 秒内新开的窗口正好命中；另外 `requestedWindows` 保存的是原始顺序，content 请求完成时 `enqueueLocked(self.requestedWindows)` 会把离屏窗口排到屏幕窗口前面，冷启动时可能先占满 4 个抓取槽。
   修复：发现请求的窗口 ID 不在 content map 中时强制刷新 content；把 `requestedWindows` 存成排序后的数组（或 completion 里重新排序）；缺图窗口保留 pending 并在 content 返回后重试。

3. **[P1] `visibleStart` 没有在会话开始时重置，第二次打开会隐藏当前/最前面的窗口。**
   `UI/SwitcherView.swift:94-112,185-191`。`beginSession` 只重置 hover，不重置 `visibleStart`。上一场滚到 13、下一场 `selectedIndex = 1` 时，`visibleStart` 被设成 1；20 个窗口的首屏从窗口 1 开始，窗口 0 不可见。
   修复：`beginSession` 和 `endSession` 都把 `visibleStart` 置 0；或按 `selectedIndex / visibleCount * visibleCount` 重新分页。

4. **[P1] 键盘翻页后 hover 会抢走键盘选择；3pt 的初始门槛也会抢初始选择。**
   `UI/SwitcherView.swift:122-150,152-157`。`select(index:)` 被键盘调用时不更新 `lastHoveredIndex` 或 hover gate；当 `visibleStart` 滚动后，指针下卡片的 `index` 已经变化，指针 1px 抖动就会触发 `onSelect`。另外 `beginSession` 的 3pt 阈值太小，自然按 Cmd+Tab 时的手抖就可能把初始 `selectedIndex = 1` 改成鼠标下的窗口。
   修复：键盘导航时显式重置 hover gate（`hoverGateLocation = NSEvent.mouseLocation`，`hoverSelectionEnabled = false`，`lastHoveredIndex = -1`）；只在指针从卡片外进入另一张卡片时触发 hover；阈值提高到 16-24pt。

5. **[P1/不确定] 没有关闭系统 Cmd+Tab symbolic hotkey，Secure Input 下也没有兜底，核心快捷键可能被原生切换器抢走。**
   `Services/HotKeyTap.swift:37-100` 只安装 `.cgSessionEventTap`，没有 `CGSSetSymbolicHotKeyEnabled`，也没有 Carbon `RegisterEventHotKey`。仓库自己的 `docs/MACOS27-NOTES.md` 把“关闭 symbolic hotkey 1/2”列为首要改动；Secure Input 下 event tap 收不到 keyDown，密码框里 Cmd+Tab 可能直接出现原生切换器。
   修复：真机先确认 26/27 的行为；若要接管系统快捷键，启动时关闭 symbolic hotkey 1/2，并在退出、SIGTERM/SIGINT 时恢复；Secure Input 场景用 Carbon 热键做兜底。此项涉及私有 API 和系统状态恢复，标记不确定。

6. **[P1] key-up 抑制范围过大，且同一 keyCode 的旧时间戳会跨会话残留。**
   `Services/HotKeyTap.swift:207-214,239-248`。`open` 为 true 时无条件吞掉所有 key-up，包括打开前已经按下、打开后才松开的键；关闭后 0.75 秒内再按同一个键，新的 key-up 会被旧时间戳吞掉，目标应用只收到 key-down、收不到 key-up，可能留下“卡键”。
   修复：只有 `consumedKeyCodes[keyCode] != nil` 时才吞 key-up；在非 open 的 keyDown 分支放行前删除该 keyCode 的旧记录；关闭时按 keyCode 清理或设置更短的 grace，并确保每个被吞 key-down 的 key-up 只被吞一次。

7. **[P2] `resetAfterPermissionChange` 没有清 `contentFetchInFlight`、没有 bump `contentGeneration`，还会短时放大并发。**
   `Services/ThumbnailService.swift:102-117`。重置时 `activeCaptures = 0`，但旧的 4 个 capture 仍可能在跑；新 `prepare` 可以再开 4 个，短时 8 个并发。旧 content 回调因为 generation 没变仍会写入，造成重置后的状态被旧请求覆盖。
   修复：reset 时递增 content/capture 的 generation，设 `contentFetchInFlight = false`；旧回调按 generation 丢弃，活跃 capture 计数按 generation 隔离，不要直接清零。

8. **[P2/不确定] `makeConfiguration` 在 `stateQueue` 上访问 `NSScreen.screens` 和 `backingScaleFactor`。**
   `Services/ThumbnailService.swift:299-318`。`NSScreen` 是 AppKit 的主线程 API，后台访问属于未定义行为；当前环境可能不崩，但不能依赖。
   修复：在主线程算好最大 `backingScaleFactor`，随 `setMaxPixelWidth`/`prepare` 传入；或改用 CoreGraphics 的线程安全显示 API。

9. **[P2/不确定] 离屏/最小化窗口可能返回全黑图，代码直接缓存，卡片显示黑块而不是 app 图标。**
   `Services/ThumbnailService.swift:278-282`。`finishCaptureLocked` 只要 image 非 nil 就缓存；ScreenCaptureKit 对最小化、Stage Manager off-stage 窗口可能返回合法的全黑/透明图。
   修复：对 `isOnScreen == false` 的图做低成本像素抽样（例如 8×8），全黑/全透明按失败处理；至少校验宽高大于 0。注意全黑窗口也可能真实存在，因此只对离屏图做这个判断。

10. **[P2] 旧会话的 pending 窗口没有清理，会占用并发槽并白等超时。**
    `Services/ThumbnailService.swift:77-100,188-217`。`prepare` 只替换 `requestedWindows`，不清 `pending`/`pendingIDs`；上一场未抓完的已关闭窗口会一直留在队列里，`pumpLocked` 仍会尝试抓它，最长占 5 秒。
    修复：`prepare` 开始时按新 snapshot 的 ID 过滤 pending，重建 `pendingIDs`；或每次 prepare 重置调度状态（注意不要打断同一批正在进行的抓取）。

11. **[P2] 面板没有设置 `sharingType = .none`，屏幕共享/录屏时可能泄露所有窗口预览。**
    `UI/SwitcherPanel.swift:7-29`。面板包含全部窗口缩略图，但使用默认 sharing type；`docs/ARCHITECTURE.md` 还声称已设置 `sharingType = .none`，实际代码没有。
    修复：`init` 中加 `sharingType = .none`。这也符合“切换器不应被外部捕获”的产品预期。

12. **[P2] 点击另一块屏幕不会关闭程序化打开的面板。**
    `UI/SwitcherPanel.swift:34-41`、`UI/SwitcherView.swift:169`。面板 frame 只是鼠标所在屏幕的 `screen.frame`，`ClickView` 也只覆盖这一块。`commitOnCommandRelease = false`（菜单栏/URL 打开）时，用户点另一块屏，面板会一直留着，没有 timer 兜底。
    修复：用 `NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown)` 监听面板外点击（关闭时移除），或把面板 frame 设为所有屏幕的 union（会挡住其他屏，需权衡）。Cmd 模式下最终会被 release timer 关闭，但程序化模式是必现。

13. **[P2/设计取舍] Cmd+Tab 主路径下静默 type-to-search 实际不可用。**
    `UI/SwitcherController.swift:99-111,132-145`。`hasCommand` 分支只处理 Tab/Esc，其他键直接 return；Cmd+Tab 模式一旦松开 Cmd 就 commit，所以用户无法在搜索框不存在的情况下输入字母搜索。
    修复：允许 Cmd 按住时的可打印字符进入 `searchBuffer`（先排除已知快捷键），或明确限制为只有 `showProgrammatically()` 支持搜索，并同步更新 README/测试。按当前“silent type-to-search”的定位，建议前者。

14. **[P2] 关闭面板后 `SwitcherView` 仍持有全部缩略图，内存不释放。**
    `UI/SwitcherView.swift:114-120`。`endSession` 只停 timer，不清 `images` 或卡片的 `thumbnailView.image`；控制器清了自己的字典，但 view 和 cards 还持有最多 80MB 的 NSImage。
    修复：`endSession`/`close` 清空 `images`，并对所有 card `setThumbnail(nil)`；下次 `update` 会从缓存重新填充。

15. **[P2/不确定] `focusedWindowID` 是死代码，前台应用的焦点窗口没有真正排到首位。**
    `Services/WindowActivator.swift:26-47` 只有定义，`WindowEnumerator.swift:101-128` 只按 CGWindowList 的 z 序排序。通常焦点窗口已经在最上层，所以实际概率不确定；但如果前台应用有浮动/工具窗口，首张卡可能不是当前窗口，初始 `selectedIndex = 1` 会切到错误窗口。
    修复：对 frontmost PID 调用 `focusedWindowID`，把匹配窗口移到该 app 分组首位；或者删掉这段 dead code 和文档里的相应承诺。

16. **[P2] 空窗口列表只 beep，Cmd+Tab 已经被 tap 吞掉，用户没有 fallback。**
    `UI/SwitcherController.swift:196-200`、`Services/HotKeyTap.swift:180-189`。枚举异常或全部被过滤时，原生切换器也不会出现。
    修复：至少显示错误提示/通知；如果要在无法打开时放行系统快捷键，需要在 tap 侧做预检或重新投递 Cmd+Tab，不能在已经吞掉事件后简单返回。

17. **[P2/不确定] `restart()` 的 0.15 秒重建存在双 start/旧线程竞争。**
    `Services/HotKeyTap.swift:124-131`。wake 和 `sessionDidBecomeActive` 可能连续触发两次 restart；两个 `asyncAfter` 都调用 `start()`，第二个在第一个 tap 还没 enable 时看到 disabled，会 stop 再建，可能留下旧线程或双 tap。`stop()` 也不等待 tap 线程退出。
    修复：把 start/stop 串行化到一个状态机或专用队列；用 pending restart token 合并重复请求；确认旧线程退出后再创建新 tap（信号量或 run loop 同步）。

18. **[P2/不确定] `.tapDisabledByTimeout` 无条件重新 enable，没有检查 Accessibility 是否已被撤销。**
    `Services/HotKeyTap.swift:138-147`。`.tapDisabledByUserInput` 分支有 `AXIsProcessTrusted()` 检查，但 timeout 分支没有；权限被撤销时盲目 re-arm 有卡住系统输入的风险（仓库文档也提到过类似案例）。
    修复：两个 disabled 分支共用权限检查；不可信时 invalidate/stop 并通知 UI，不要 re-arm。

19. **[P3] 应用排序每次打开最多做 64 次 bundle ID 查询，失败的应用查找也不缓存。**
    `Services/AppOrderTracker.swift:60-86`、`Services/WindowEnumerator.swift:45-50`。`runningApplications(withBundleIdentifier:)` 在面板打开前的主线程执行；`application(for:)` 对 nil 结果每次窗口都重试。
    修复：一次取 `NSWorkspace.shared.runningApplications` 建 bundleID→app 映射；`applicationsByPID` 缓存 nil（用 `[pid_t: NSRunningApplication?]`）。

20. **[P3] 菜单 action 中重建整个状态栏菜单，可能造成 tracking 期间闪烁/状态不一致。**
    `UI/StatusBarController.swift:49-142,183-187`。`toggleLaunchAtLoginAction` 调 `refresh()`，`refresh` 直接 `menu.removeAllItems()`；菜单还在 tracking 时重建 item 不理想。
    修复：action 里只更新对应 item 的 `state`，不要在 tracking 中重建整个 menu。

21. **[P3] 崩溃日志使用 `queue.sync`，存在崩溃处理器自锁死的风险。**
    `Services/Diagnostics.swift:67-81`。如果未捕获异常恰好发生在 file-log 队列，`writeCrash` 的 `queue.sync` 会等待自己，日志丢失且 crash reporter 挂起。
    修复：崩溃路径用独立锁或直接同步写文件，不要等待同一个串行队列。

22. **[P3] 长标题只有截断，没有 app 名/提示；20+ 窗口没有页码或总数提示。**
    `UI/SwitcherView.swift:33-37,205-239`、`UI/WindowCardView.swift:45-49,101-125`。固定 176pt 卡片 + 单行 `byTruncatingTail`，长标题不会撑破布局，但用户看不到完整标题；卡片只显示 `displayTitle`（标题为空才显示 app 名），跨应用同名窗口无法区分；分页后也没有“还有多少窗口”的提示。
    修复：给标题加 `toolTip`；第二行显示 appName（或选中时显示）；bar 右侧加 page indicator。布局本身没有溢出问题。

## 已确认没问题的点

- **卡片子视图点击会转发到 `WindowCardView.mouseDown`。** 用 AppKit 小实验验证：`NSImageView`/`NSTextField` 的默认 `mouseDown` 会沿 responder chain 调到父视图；点击缩略图、标题和占位图都能到达卡片。真实“非激活面板首次点击”仍建议真机再测一次。
- **`SwitcherPanel.orderFrontRegardless()` 能在 `NSApp.hide(nil)` 后重新显式显示 accessory app 的面板。** 小实验验证：hide 后新 panel `orderFrontRegardless` 会让 app 取消 hidden，窗口进入 on-screen 列表；直接 `alphaValue = 1` 也避开了 AppKit 动画把背景窗口留在 alpha 0 的问题。
- **当前调用图没有发现 `stateQueue.sync` 死锁。** `stateQueue.sync` 的调用点都在主线程，stateQueue 内部没有 `DispatchQueue.main.sync`；HotKeyTap 的 NSLock 临界区都很短，且在 dispatch/log 前释放。NSScreen 后台访问和 reset 竞态是另外的问题。
- **缩略图 token/timeout 机制基本正确。** 超时会释放并发槽，迟到回调通过 `captureTokens[windowID] == token` 丢弃；`activeCaptures` 只在校验 token 后递减，不会重复扣减。
- **CF 桥接比较防御。** `WindowEnumerator` 用 `as?`、`CGRect(dictionaryRepresentation:)` 和 layer/alpha/bounds guard，没有强制解包；`WindowActivator` 的 `dlsym` 签名、`CFGetTypeID` 检查和 `AXValueGetType` 检查都合理。
- **卡片复用逻辑正确。** 预先创建 8 个卡片，`layout` 时隐藏多余卡片；每次 `configure` 都覆盖 index、windowID、title、thumbnail 和 selected，隐藏卡片不会把旧数据带进新会话（内存不释放是另一个问题）。
- **1/7/8/20 窗口的布局数学没有越界。** 在 1470pt 屏上单页 7 张，bar 宽 1376pt，卡片都在 bar 内；1 张时 bar 宽 236pt，屏幕宽度 guard 通过后也能居中。长标题由 `byTruncatingTail` 截断，不会撑破卡片。
- **提交/关闭顺序在主线程串行。** `commit` 先 `close` 再异步激活；`isOpen` guard 可以挡住 timer 和 flagsChanged 的重复 commit，未发现双提交竞态。
- **窗口过滤和 app 排序的基本面正确。** 自身 PID、layer 非 0、alpha、过小/过大窗口、`.prohibited` 应用都有过滤；bundle ID 排除、无 bundle ID 时用 PID、MRU 持久化及 reset 逻辑都能工作。
- **面板非激活配置本身正确。** `.borderless + .nonactivatingPanel`、`canBecomeKey/Main = false`、`.popUpMenu`、`canJoinAllSpaces + fullScreenAuxiliary + stationary`、`hidesOnDeactivate = false`、`animationBehavior = .none` 符合这类切换器的常规做法；Escape 由事件 tap 处理。

## 测试清单

- [ ] 1、7、8、20、40 个窗口，分别在 1440/1470/1920/6K 屏；滚动到中后段关闭再打开，检查首屏是否从窗口 0 开始。
- [ ] 200 字符长标题、多个应用同名窗口；检查截断、tooltip/app 名和选中态是否正常。
- [ ] 鼠标先移动 4pt，再用 Tab/方向键翻页；之后让指针抖动 1px，确认 hover 不会覆盖键盘选择。
- [ ] 先打开一个窗口，再在启动后 2 秒内 Cmd+Tab；确认新窗口有缩略图，不是永久 app 图标。
- [ ] 冷启动首次打开，观察日志中的抓取顺序：屏幕上的窗口应先于离屏窗口占用 4 个槽。
- [ ] 打开一个无响应/窗口很多的 app，选中它的窗口并计时；确认主线程不会卡住数秒。
- [ ] 快速点按 Cmd+Tab（面板出现前就松开 Cmd）和按住 0.2 秒再松开；确认面板会 commit 且不残留。
- [ ] 先按住字母键，再打开切换器并松开字母键；确认目标应用没有卡键（当前第 6 条会失败）。
- [ ] 唤醒机器、切换用户会话、连续两次触发 restart；确认没有双 tap、快捷键仍可用。
- [ ] 在切换器打开时撤销 Accessibility；确认系统键盘不冻结，recheck 后能恢复。
- [ ] 在密码框/1Password/KeePassXC 的 Secure Input 下按 Cmd+Tab；记录是否出现原生切换器，作为第 5 条的依据。
- [ ] 菜单栏 programmatic 打开面板后点另一块屏幕；确认面板会关闭（当前会残留）。
- [ ] 屏幕共享/录屏时打开切换器；确认面板不会出现在共享画面里（修复 `sharingType` 后）。
- [ ] 在 content 请求进行中切换屏幕录制权限；确认缩略图能恢复，不会长时间空白。
- [ ] 打开含 80 张缩略图的列表并关闭；用 Instruments/内存面板确认 view 不再持有图片。
- [ ] `--self-test` 与 `--ui-test`：报告生成、缩略图样本非全黑、面板截图非空。
- [ ] 其他 app 全屏、两个 Space、Mission Control 打开时；确认面板可见且不会把全屏 app 踢出 Space。
