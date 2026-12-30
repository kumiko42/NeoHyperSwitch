# NeoHyperSwitch

NeoHyperSwitch 是一个面向现代 macOS 的**窗口级切换器**。按下 `⌘Tab` 时，它显示一个紧凑的窗口预览条：窗口不多时是一行，超过一行能放下的数量就自动换行，直到占满屏幕高度后才上下滚动；界面和交互参考旧版 HyperSwitch 0.3.10。默认只显示当前可见窗口；Mission Control 会显示的其他窗口（浮层、模态对话框等）默认包含，其他 Space 和最小化窗口可在设置中开启。松开 `⌘` 即可切换到选中的窗口。应用通常以菜单栏图标运行（`LSUIElement`），也可以选择显示 Dock 图标。

项目此前叫 **HyperSwitch NG**，从 2.0.0 起改名为 **NeoHyperSwitch**。它是 HyperSwitch 的独立重写：使用 Swift 6.4、SwiftPM、AppKit、ScreenCaptureKit、Accessibility 和 CGEventTap，不包含旧版源代码。目标是在 macOS 14 及以上系统上恢复“按窗口切换”的体验，同时解决旧版长期存在的崩溃、预览卡顿和系统兼容问题。本机 macOS 27.0.1 上构建并验证主要流程。

## 为什么重写

旧版 HyperSwitch 长期没有维护，依赖的旧截图 API 已弃用，兼容性和稳定性都成问题，实际还会遇到随机崩溃、面板打开慢和缩略图卡住。与其在旧代码上打补丁，这个项目重新实现了打开路径、缩略图调度和错误隔离。

## 功能

- `⌘Tab` 窗口级切换；快速点一下 `⌘Tab` 会直接切到上一个窗口，面板完全不出现；按住 `⌘` 超过显示延迟才显示切换条。`Shift+⌘Tab` 反向切换；`⌘` + 反引号键只切换当前应用的窗口。
- 切换条出现前有一段 pending 阶段：窗口列表已枚举、选中项已确定、面板已在屏幕外完成布局，但还没有绘制。延迟期间继续按 `Tab` / `⌘` + 反引号键会静默循环；按方向键、输入字符或 `Backspace` 会立即显示面板；`Esc` 取消，`Return` 确认。
- 面板显示后，单独按一下 `Shift` 后退一个窗口，按住 `Shift` 持续后退。鼠标悬停只有在面板可见后才参与选择。
- 自动换行的预览网格：深色半透明（约 0.93 alpha）圆角条内，每个窗口默认约 176pt 宽，标题居中放在预览下方。列数由屏幕宽度决定（1470pt 宽屏幕约 7 列）；窗口多于一行时自动加行，直到屏幕高度放不下，之后按整行上下滚动并跟随选择，条右侧显示细滚动指示。`↑` / `↓` 按行移动（到头时回到另一端的同一列）。
- 选中项使用浅灰圆角背景，预览带 1px 浅色边框，标题为 semibold；支持 System / Dark / Light 主题。
- 卡片只显示预览和标题；标题为空时回退到应用名，没有应用图标/应用名行。缩略图中央显示一个小应用图标，缩略图未到时预览区域显示放大的应用图标占位。
- 输入字符会静默跳到第一个匹配窗口（匹配标题、应用名或 bundle ID）；`Backspace` 编辑缓冲区，没有搜索框或过滤列表。
- 键盘导航：`←` / `→` 逐个移动，`↑` / `↓` 按当前可见数量跳转，`Tab` 前后移动，`Return` 确认，`Esc` 取消。
- 鼠标悬停选中，滚轮切换选择，点击卡片激活；点击条外区域取消。
- 默认只显示当前屏幕、当前 Space 的可见窗口；可在设置中包含其他 Space / 屏幕的窗口。
- 默认开启“包含 Mission Control 会显示的所有窗口”：额外列出浮层、模态对话框、后台代理/XPC 服务和 NeoHyperSwitch 自己的设置/引导窗口，并排除 Dock、控制中心、通知中心等系统 UI。
- 按窗口记录最近使用顺序：当前窗口排第一，上一个使用的窗口排第二，同一应用的多个窗口互不影响。也可在设置中改为按应用分组排列；两种方式下快速 `⌘Tab` 都回到上一个使用的窗口。
- 缩略图内存缓存；应用启动后在后台预取窗口、图标和缩略图。
- 激活不做人为延迟：优先用 SkyLight 私有 API 一次把目标窗口提到最前，失败时自动回退到公开 API；缩略图尺寸/质量、主题、大图标、隐藏动画、排除应用、登录时启动均可配置；菜单栏权限状态与 Setup 引导；URL 命令。
- 菜单栏使用自绘的模板图标（窗口卡片条），不再是系统“屏幕镜像”图标；应用图标由 `Scripts/make-icon.swift` 生成。

## 系统要求

| 项目 | 说明 |
| --- | --- |
| 运行系统 | macOS 14.0 或更高 |
| 本机验证 | macOS 27.0.1（26A434） |
| 构建工具 | Swift 6.4 工具链（Xcode Command Line Tools 即可） |
| 构建产物 | `dist/NeoHyperSwitch.app`，使用本地稳定签名身份，未公证 |
| Bundle ID | `io.github.kumiko42.neohyperswitch` |

## 权限

NeoHyperSwitch 需要系统隐私权限才能拦截快捷键、读取窗口列表和抓取缩略图。首次运行时不会自动获得权限，需要手动授权。应用有意不关闭系统 `⌘Tab` / `⌘⇧Tab` 快捷键（symbolic hotkey）：Secure Input 下事件 tap 收不到按键时，macOS 可能回退到原生 `⌘Tab` 切换器，这是安全取舍，不是本应用实现的兜底。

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

### 为什么更新后不用重新授权

macOS 的辅助功能 / 屏幕录制权限（TCC）绑定到应用签名中的 **designated requirement**，不是简单的应用名或路径。旧的 ad-hoc 签名（`codesign -s -`）没有证书，requirement 只能落在代码哈希（cdhash）上；每次构建哈希都变，系统就把它当成一个全新应用，所以每次更新都要重新授权。

现在 `build.sh` 会自动调用 `Scripts/setup-signing.sh`，在本机创建一次自签名的 **NeoHyperSwitch Local Signing** 身份，并用它给每次构建签名：

- 身份放在独立钥匙串 `~/Library/Application Support/NeoHyperSwitch/Signing/signing.keychain-db`，随机密码写在同目录的 mode 600 文件里；不写入登录钥匙串，也不修改钥匙串搜索列表和信任设置，构建时不会弹密码框。
- designated requirement 变成 `identifier "io.github.kumiko42.neohyperswitch" and certificate leaf = H"…"`，多次构建完全一致，TCC 授权因此能保留。
- 安装后需要授权一次；之后覆盖安装、重新构建都不会再要求授权。
- 删除 `~/Library/Application Support/NeoHyperSwitch/Signing/` 会生成新证书，权限需要再授权一次。
- `SIGN_IDENTITY="Apple Development: …" ./build.sh` 可改用真实证书；`ADHOC=1 ./build.sh` 强制退回 ad-hoc 签名（用于排查，不保留权限）。

对外分发到其他 Mac 仍应使用 Developer ID 证书并做公证（notarization）；本项目当前没有做这一步。

### 从 HyperSwitch NG 1.x 升级

2.0.0 改了应用名、target、bundle ID 和签名身份，旧版 1.x 的授权不能直接沿用：

1. 退出旧版 HyperSwitch NG；确认菜单栏里没有两个切换器同时运行。
2. 删除旧的 `HyperSwitch.app`（或至少移出“应用程序”目录），再安装 `dist/NeoHyperSwitch.app` / `/Applications/NeoHyperSwitch.app`。
3. 按上一节重新授予一次辅助功能和屏幕录制权限；这是因为 bundle ID 和签名都变了，属于预期行为。
4. 旧版 `com.hyperswitch.ng` 域的偏好会在首次启动时导入一次（快捷键、主题、缩略图、窗口过滤、排除列表、应用顺序等），旧域本身不会被删除。
5. 旧 URL scheme `hyperswitch-ng://` 仍然接受；新 scheme 是 `neohyperswitch://`。日志目录改为 `~/Library/Logs/NeoHyperSwitch/`。
6. GitHub 仓库已从 `kumiko42/new-hyperswitch` 改名为 [`kumiko42/NeoHyperSwitch`](https://github.com/kumiko42/NeoHyperSwitch)；GitHub 会自动重定向旧地址，已有克隆可执行 `git remote set-url origin https://github.com/kumiko42/NeoHyperSwitch.git`。

## 构建与安装

```bash
# 构建 release 版本、组装 dist/NeoHyperSwitch.app 并用本地稳定身份签名
./build.sh

# 运行
open dist/NeoHyperSwitch.app

# 或者一步构建并运行
make run
```

安装到“应用程序”目录（推荐，路径稳定，登录项更不容易失效）：

```bash
# 退出并原地替换 /Applications/NeoHyperSwitch.app，然后重新启动
make install

# 等价于
./build.sh --install
```

安装会先让正在运行的 NeoHyperSwitch 退出，再用 `rsync --delete` 原地替换 `/Applications/NeoHyperSwitch.app` 并重新启动。因为每次构建使用同一个本地签名身份，权限不会因为更新而丢失；路径不变也有利于登录项保持有效。

其他命令：

```bash
make build   # 等同于 ./build.sh
make debug   # 只执行 swift build（debug），不组装 .app
make test    # 运行单元测试（窗口次序逻辑），不需要系统权限
make self-test    # 构建并运行 --self-test，输出 ~/Library/Logs/NeoHyperSwitch/self-test.log
make switch-test  # 构建并在最近两个窗口间真实切换几次，检查结果（约 6 秒，期间不要操作键盘）
make icon    # 重新生成 Resources/NeoHyperSwitch.icns
make clean   # 删除 .build、.build-codex 和 dist

swift Scripts/make-icon.swift   # 直接运行图标脚本
```

应用图标由 `swift Scripts/make-icon.swift` 生成到 `Resources/NeoHyperSwitch.icns`，脚本按 824pt 圆角方形、1024 画布的 macOS 26/27 图标网格绘制；`build.sh` 会自动复制进应用包。

## 使用

- 快速点一下 `⌘Tab`：直接切到上一个窗口，面板不会闪一下。这是通过 pending 阶段实现的：窗口列表和布局已经准备好，但按住 `⌘` 的时间没到 `Show switcher after`（默认 120ms）就不绘制。
- 按住 `⌘` 超过显示延迟：切换条出现，之后反复按 `Tab` 在窗口间移动；松开 `⌘` 激活当前选中的窗口。
- 延迟期间继续按 `Tab` 或 `⌘` + 反引号键会静默继续循环；按 `←` / `→`、输入字符、`Backspace` 会立即显示面板；`Esc` 取消，`Return` 提交。
- `Shift+⌘Tab` 从反方向打开，默认选中最后一个窗口。面板打开后，单独按一下 `Shift` 后退一个窗口；按住 `Shift` 会自动重复后退。
- `←` / `→` 逐个移动，`↑` / `↓` 按当前可见数量跳转，`Tab` 前后移动，`Return` 确认，`Esc` 取消。
- 输入文字会静默跳到第一个匹配窗口，`Backspace` 删除搜索缓冲区字符；没有可见搜索框或过滤列表。
- 鼠标悬停会改变选中项（面板可见后），滚轮切换选择，点击卡片立即切换；点击条外区域取消。条外背景不压暗，面板仍是全屏透明点击层。
- 面板位于鼠标所在屏幕，横条水平居中并略高于屏幕中心（约 49–50%）。切换器打开期间，其他 `⌘` 组合键会被吞掉，不会发送到后台应用。
- Preferences / Setup 会在当前 Space 打开并置于最前。应用已经在运行时再次打开它（Finder、Spotlight、Launchpad、`open -a NeoHyperSwitch`）会显示 Preferences；菜单栏图标和 Dock 图标都隐藏时，这就是回到设置的入口。

菜单栏菜单还提供：Show Switcher、Preferences…、Window Filters…、Permissions 子菜单（Accessibility / Screen Recording / Input Monitoring 状态、Setup…、Recheck）、Launch at Login、Reset Window Order、About NeoHyperSwitch、Quit NeoHyperSwitch。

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

## 架构摘要

```text
CGEventTap（独立线程，.userInteractive）
    └─ 主线程 → SwitcherController
        ├─ pending：WindowEnumerator（WindowServer → WindowFilter → WindowOrdering）
        │            → 面板在屏幕外完成布局，不绘制
        ├─ showDelay 到期 → panel.reveal()
        ├─ SwitcherPanel / SwitcherView / WindowCardView：自动换行的预览网格
        └─ commit → WindowActivator
                     ├─ SkyLight.focus（私有 API，一次事务）
                     └─ 回退：NSRunningApplication.activate + AX raise

FocusTracker：自己的切换 + NSWorkspace 激活 + 后台 AX 焦点监听 → 窗口最近使用顺序
ThumbnailService：ScreenCaptureKit 异步抓取 → NSCache → 逐张回填
ProcessPriority：进程级 activity + 会话级 .latencyCritical，避免 App Nap 降级
```

核心原则是**主线程只做快操作**：打开路径以 `CGWindowList` 和 `NSWorkspace` 的应用状态为主，不调用 Accessibility；缩略图在串行状态队列中调度，最多 4 个并发，带 5 秒 / 2 秒超时和缓存。完整的数据流、并发模型、签名与文件地图见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

## 性能

在**本机 macOS 27.0.1** 上，预热后打开面板通常约 3–8 ms；应用刚启动后的第一次打开约 15–35 ms（窗口表面首次创建，受系统负载影响）。快速 `⌘Tab` 不显示面板，只提交选择，因此没有首帧绘制成本。应用启动后会在后台预取当前可见窗口列表、应用图标和缩略图；启动后的第一次打开如果预取尚未完成，可能短暂显示应用图标占位，随后自动回填。面板显示不等待缩略图抓取。

2.0 还去掉了松开 `⌘` 后的人为激活延迟，并用 SkyLight 把“选中窗口到最前”合并成一次 WindowServer 事务；应用顺序查询也不再对每个记住的应用调用一次 `runningApplications(withBundleIdentifier:)`。以上为本机测量，不构成对全部 macOS 27 环境的兼容性保证。

## 相对旧版修复了什么

### 随机崩溃

- 删除旧版不安全的截图 / 缓存路径，`CGWindowList` 返回的字典逐字段用可选值解析，异常数据直接跳过。
- 窗口枚举完全不调用 AX；激活时才解析选中窗口，AX 消息超时 0.25 秒。
- 事件 tap 超时后自动恢复；Accessibility 被撤销时停止重新启用，避免系统输入卡死。
- 缩略图并发上限 4，单个窗口失败被隔离；窗口解析和截图路径不使用强制解包。
- 未捕获 Objective-C 异常写入日志，方便事后定位。

### 预览慢或卡住

- 面板打开时同步读取窗口快照，先显示缓存缩略图，再异步补齐。屏幕上的窗口优先抓取，过小的离屏工具窗口跳过。
- ScreenCaptureKit 内容列表请求 6 秒超时；屏幕上的窗口截图 5 秒、离屏窗口 2 秒超时；超时保留并发槽位，避免向不健康的 WindowServer 继续提交，迟到回调仍由 token 校验。离屏近空白帧会丢弃并显示应用图标占位。
- 缩略图缓存 80 张、约 80 MB；1 秒内不重复抓取同一窗口；启动时后台预取窗口、图标和缩略图。拿不到缩略图时显示应用图标占位。
- 鼠标悬停用 40ms 指针轮询和移动阈值，不依赖非激活面板的 mouse-moved 事件。
- 快速切换不再先绘制面板再消失，减少首帧布局和合成开销。

### 激活慢、切错窗口

- 去掉“松开 `⌘` 后延迟 N 毫秒再激活”的人为等待。
- 优先调用 SkyLight 的 `_SLPSSetFrontProcessWithOptions`（带窗口 ID 和 `kCPSUserGenerated`）以及两条 `SLPSPostEventRecordTo`，一次把目标窗口置前并设为 key；最小化 / 其他 Space 的窗口先用 AX 取消最小化。
- 私有符号通过 `dlsym` 解析，缺失时自动回退到 `NSRunningApplication.activate(options: [])` + AX raise，不再使用会把这个应用所有窗口一起拉前的 `.activateAllWindows`。
- AX raise 和 main/focused 设置仍在该串行队列执行，但不阻塞用户看到的切换；每次激活都会记录耗时和使用的路径。
- 打开路径不再对每个记住的应用调用一次 `NSRunningApplication.runningApplications(withBundleIdentifier:)`，应用顺序直接使用枚举器已经拿到的 bundle ID 映射。

### macOS 26/27 适配

- 用 `SCScreenshotManager.captureImage` 替代旧截图 API（`CGWindowListCreateImage` 在 macOS 26 起运行时符号已移除）。
- 使用现代 `NSWorkspace` / `NSRunningApplication` API。
- 激活时优先用 `_AXUIElementGetWindow` 私有符号做窗口匹配；符号不可用时回退到“标题 + frame”，仍失败则至少激活所属应用。
- 默认使用本地稳定签名身份，更新后不再重置 TCC 权限。

## 验证记录

1.0.0 曾在本机 macOS 27.0.1（26A434）上做过压力测试（连续 30 次 `⌘Tab`、15 次显示/隐藏无崩溃，内存约 55–60 MB）。2.0.0 已在同一台机器上完成 release 构建、稳定签名校验和 `--self-test` 自检（窗口枚举、SkyLight 符号可用、旧偏好导入）；快速切换、SkyLight 激活和新设置窗口的交互验证需要先给新签名身份授权，尚未逐项回归。以上为本机验证，不构成对全部 macOS 27 环境的兼容性保证。

## 故障排查

**`⌘Tab` 完全没反应**

1. 确认辅助功能权限已开启，并在 Setup 窗口或 Permissions 页点 **Recheck**。
2. 退出并重新启动 NeoHyperSwitch。事件 tap 在启动时创建；系统唤醒或切换用户会话后会自动重启。
3. 检查是否有其他切换器（旧版 HyperSwitch、HyperSwitch NG、AltTab 等）占用了快捷键；两个切换器同时运行会互相抢事件。
4. 如果当前应用开启了 Secure Input（密码框、部分终端），事件 tap 收不到按键，macOS 可能回退到原生 `⌘Tab`；关闭该输入框或应用后 NeoHyperSwitch 恢复接管。
5. 查看日志确认事件 tap 是否启动：

```bash
log stream --predicate 'subsystem == "io.github.kumiko42.neohyperswitch"' --info
```

**面板能打开，但没有缩略图**

- 检查屏幕录制权限；授权后必须重启应用。
- 刚启动后的第一次打开会显示应用图标占位，后台预取完成后自动回填。
- 部分窗口不允许 ScreenCaptureKit 共享（受 DRM 保护、特殊图层等），这类窗口只显示应用图标，属于预期行为。

**快速点 `⌘Tab` 时面板不出现**

- 这是设计行为：松开 `⌘` 发生在 `Show switcher after` 之前时，直接提交选中窗口，不绘制面板。想每次都看到面板，把 General 页的该值调小（0 会立即显示）。

**已经授权，应用仍显示 Not Granted**

- 检查是否换了签名身份（例如使用了 `ADHOC=1`，或删除了 `~/Library/Application Support/NeoHyperSwitch/Signing/`）。身份变化后需要重新授权一次。
- 如果应用在列表里但开关无效，先移除再重新添加，或重置对应权限：

```bash
tccutil reset Accessibility io.github.kumiko42.neohyperswitch
tccutil reset ScreenCapture io.github.kumiko42.neohyperswitch
```

- 重置后重新启动应用，再完成一次授权。

**某个窗口找不到**

- 该窗口可能不是可切换的层级、透明度为 0、尺寸过小，或属于被排除的系统应用。
- 检查 Preferences → Windows 中的排除列表，以及是否关闭了“Include all windows that Mission Control shows”。
- 默认只显示当前屏幕、当前 Space 的可见窗口；最小化窗口需要开启 “Include windows from other Spaces and minimized windows”，多屏窗口需要开启 “Include windows from other displays”。
- 后台代理的窗口只有在开启“Include all windows…”且窗口可见、至少 160×100 时才会列出。

**日志位置**

```text
~/Library/Logs/NeoHyperSwitch/NeoHyperSwitch.log
~/Library/Logs/NeoHyperSwitch/NeoHyperSwitch.log.old
```

日志超过 1 MB 会轮换。`log stream` 能看到 os.Logger 输出，文件日志适合从 Finder 启动、没有终端的情况。

**诊断模式**

```bash
# 枚举窗口、抓取缩略图并写报告
open -n dist/NeoHyperSwitch.app --args --self-test

# 连按几次 ⌘Tab，检查是否在最近两个窗口间来回切换
open -n dist/NeoHyperSwitch.app --args --switch-test

# 打开面板并截图
open -n dist/NeoHyperSwitch.app --args --ui-test
```

三者都会在结束时退出。`--switch-test` 写入 `switch-test.log`。`--self-test` 写入 `self-test.log` 和 `self-test-thumbnail.png`，`--ui-test` 写入 `self-test-panel.png`，文件都在 `~/Library/Logs/NeoHyperSwitch/`。报告包含权限、事件 tap、SkyLight 是否可用、窗口数量和窗口列表；没有屏幕录制权限时缩略图数量为 0。

## 已知限制

- 默认只显示当前屏幕、当前 Space 的可见窗口；最小化、其他 Space、其他屏幕的窗口需在 Windows 页开启对应选项。
- 窗口多到屏幕放不下时按整行滚动，没有页码或可见搜索框；输入搜索只跳到第一个匹配，不显示过滤列表。
- 用于快速切换的 pending 阶段依赖松开 `⌘` 的事件；如果系统在极短时间内丢弃了该事件，`0.02s` 轮询会兜底提交，但极端情况下仍可能多显示一次面板。
- Secure Input 开启时事件 tap 收不到按键，macOS 可能回退到原生 `⌘Tab`；应用有意保留系统快捷键，不提供 Carbon 热键兜底。
- 激活优先使用 SkyLight 私有 API。Apple 未来修改或移除这些符号时，应用会自动回退到公开的 `NSRunningApplication` + AX 路径；回退路径可能稍慢，也可能只能激活所属应用。
- 并非所有窗口都能被 ScreenCaptureKit 捕获；不可捕获时只显示应用图标占位。
- 受 Accessibility 限制，其他 Space / Stage Manager off-stage 的窗口可能只能激活所属应用，无法精确切到窗口。
- TCC 权限绑定签名身份。首次使用新身份要授权一次；删除本地签名钥匙串或改用 ad-hoc 后会再次要求授权。
- 首次启动必须手动授权；没有自动更新、Sparkle 更新源、匿名统计和公证分发。
- 全局窗口快捷键的修饰键可选，但键固定为 Tab；当前应用快捷键固定为 `§` / 反引号键，没有任意键录制。
- 旧版 App Switcher 页的图标模式、默认窗口、自动激活等旧架构行为未实现；这些控件已移除，不再以禁用状态展示。
- “Show full size previews on hover”、背景颜色和模糊背景未实现。
- 切换器一次只在一个屏幕上显示（鼠标/主屏，可在 General 选择），不会同时在多屏铺开。
- 面板设置了 `sharingType = .none`，默认不会出现在系统截图/屏幕共享画面中；`--ui-test` 通过视图渲染生成面板截图。
- 单元测试只覆盖窗口次序逻辑；界面、激活和缩略图仍以 `make self-test`、`make switch-test`、手动运行和日志为主。
- 窗口的使用顺序只在运行期间记录；启动时按屏幕上的前后层叠顺序估计。不支持 Accessibility 焦点通知的应用，应用内连续切换多个窗口时可能只记住最后一个。

## 与旧版 HyperSwitch 的关系

HyperSwitch 最初由 **Christian Baumgart（bahoom）** 开发。NeoHyperSwitch（前身 HyperSwitch NG）是受其启发的独立重写，使用相同的产品理念和相近的紧凑横条交互，但**不包含旧版源代码**，也不是旧项目的官方延续。旧版的设计和名称归原作者所有，新代码以 MIT 许可证发布，详见 [LICENSE](LICENSE)。

## 许可证

新代码采用 MIT 许可证。你可以自由使用、修改、分发，但需保留版权声明和许可声明。HyperSwitch 名称及原版应用由 Christian Baumgart 创作；本项目仅以该名称说明来源和兼容目标。
