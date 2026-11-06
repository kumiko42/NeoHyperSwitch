# HyperSwitch NG

HyperSwitch NG 是一个面向现代 macOS 的**窗口级切换器**。按下 `⌘Tab` 时，它显示一条紧凑的横向窗口预览条，而不是全屏网格；界面和交互参考旧版 HyperSwitch 0.3.10。当前默认只显示当前可见窗口，可在设置中包含其他 Space 和最小化窗口。松开 `⌘` 即可切换到选中的窗口。应用以菜单栏图标运行（`LSUIElement`），没有 Dock 图标。

本项目是 HyperSwitch 的独立重写：使用 Swift 6.4、SwiftPM、AppKit、ScreenCaptureKit、Accessibility 和 CGEventTap，不包含旧版源代码。目标是在 macOS 14 及以上系统上恢复“按窗口切换”的体验，同时解决旧版长期存在的崩溃、预览卡顿和系统兼容问题。在本机 macOS 27.0.1 上构建并验证主要流程。

## 为什么重写

旧版 HyperSwitch 长期没有维护，依赖的旧截图 API 已弃用，兼容性和稳定性都成问题，实际还会遇到随机崩溃、面板打开慢和缩略图卡住。与其在旧代码上打补丁，这个项目重新实现了打开路径、缩略图调度和错误隔离。

## 功能

- `⌘Tab` 窗口级切换；`Shift+⌘Tab` 反向切换；面板打开后单独按一下 `Shift` 后退一个窗口，按住 `Shift` 持续后退；`⌘\`` 只切换当前应用的窗口。
- 单行横向预览条：深色半透明（约 0.93 alpha）圆角条内，每个窗口默认约 176pt 宽，标题居中放在预览下方；1470pt 宽屏幕通常可见约 7 个，更多时整行跟随选择水平滚动，没有分页、页码、页脚或网格视图。
- 选中项使用浅灰圆角背景，预览带 1px 浅色边框，标题为 semibold；支持 System / Dark / Light 主题。
- 卡片只显示预览和标题；标题为空时回退到应用名，没有应用图标/应用名行。缩略图中央显示一个小应用图标，缩略图未到时预览区域显示放大的应用图标占位。
- 输入字符会静默跳到第一个匹配窗口（匹配标题、应用名或 bundle ID）；`Backspace` 编辑缓冲区，没有搜索框或过滤列表。
- 键盘导航：`←` / `→` 逐个移动，`↑` / `↓` 按当前可见数量跳转，`Tab` 前后移动，`Return` 确认，`Esc` 取消。
- 鼠标悬停选中，滚轮切换选择，点击卡片激活；点击条外区域取消。
- 默认只显示当前屏幕、当前 Space 的可见窗口；可在设置中包含其他 Space / 屏幕的窗口。
- 应用 MRU 按 bundle ID 持久化；当前前台应用排第一，上一个应用排第二。
- 缩略图内存缓存；应用启动后在后台预取窗口、图标和缩略图。
- 可配置全局快捷键（修饰键、当前应用快捷键开关）、激活延迟、缩略图尺寸/质量、Dock/菜单栏显示、隐藏动画、排除应用、登录时启动；菜单栏权限状态与 Setup 引导；URL 命令。

## 系统要求

| 项目 | 说明 |
| --- | --- |
| 运行系统 | macOS 14.0 或更高 |
| 本机验证 | macOS 27.0.1（26A434） |
| 构建工具 | Swift 6.4 工具链（Xcode Command Line Tools 即可） |
| 构建产物 | `dist/HyperSwitch.app`，ad-hoc 签名，未公证 |

## 权限

HyperSwitch NG 需要系统隐私权限才能拦截快捷键、读取窗口列表和抓取缩略图。首次运行时不会自动获得权限，需要手动授权。应用有意不关闭系统 `⌘Tab` / `⌘⇧Tab` 快捷键（symbolic hotkey）：Secure Input 下事件 tap 收不到按键时，macOS 可能回退到原生 `⌘Tab` 切换器，这是安全取舍，不是本应用实现的兜底。

| 权限 | 是否必需 | 用途 |
| --- | --- | --- |
| 辅助功能（Accessibility） | 必需 | 拦截 `⌘Tab`、激活并提升选中的窗口 |
| 屏幕录制（Screen Recording） | 必需（缩略图） | 通过 ScreenCaptureKit 抓取窗口预览；拒绝后仍可切换，但只显示应用图标占位 |
| 输入监控（Input Monitoring） | 可选 | 部分系统上作为事件 tap 的补充授权 |

授权步骤：

1. 启动 `dist/HyperSwitch.app`。未完成引导或缺少权限时，应用会自动打开 Setup；也可以从菜单栏选择 **Setup Required…**，或打开 `hyperswitch-ng://setup`。
2. 在 Setup 窗口点击 **Accessibility** 对应的 **Open Settings…**，在“系统设置 → 隐私与安全性 → 辅助功能”中打开 HyperSwitch。macOS 可能要求 Touch ID 或登录密码确认，这是系统权限修改的正常步骤。
3. 点击 **Screen Recording** 对应的 **Open Settings…**，在“系统设置 → 隐私与安全性 → 屏幕录制”中打开 HyperSwitch。系统可能要求退出并重新打开应用。
4. Input Monitoring 通常不必开启；只有在确认事件 tap 无法工作时，再到“隐私与安全性 → 输入监控”中授权。
5. 回到 Setup 窗口点击 **Recheck**。如果状态仍不正确，点击 **Relaunch HyperSwitch**，或手动退出后重新打开。

如果应用已经出现在列表中但开关是打开的，仍然没有权限，通常是 ad-hoc 签名重建导致 TCC 记录失效。先把应用从列表中移除（`−`），再重新添加。

## 构建与安装

```bash
# 构建 release 版本并组装 dist/HyperSwitch.app
./build.sh

# 运行
open dist/HyperSwitch.app

# 或者一步构建并运行
make run
```

其他命令：

```bash
make debug   # 只执行 swift build（debug），不组装 .app
make clean   # 删除 .build 和 dist
```

应用图标由 `swift Scripts/make-icon.swift` 生成到 `Resources/HyperSwitch.icns`，`build.sh` 会自动复制进应用包。

安装到“应用程序”目录（推荐，路径稳定，权限和登录项更不容易失效）：

```bash
# 如果已经安装旧版 HyperSwitch，先退出并把旧版改名备份，避免两个
# 切换器同时抢 ⌘Tab；同时到“系统设置 → 通用 → 登录项”移除旧版登录项。
mv /Applications/HyperSwitch.app /Applications/HyperSwitch-old.app
cp -R dist/HyperSwitch.app /Applications/
open /Applications/HyperSwitch.app
```

## 使用

- 按住 `⌘`，反复按 `Tab` 在窗口间移动；松开 `⌘` 激活当前选中的窗口。
- `Shift+⌘Tab` 从反方向打开，默认选中最后一个窗口。面板打开后，单独按一下 `Shift` 后退一个窗口；按住 `Shift` 会自动重复后退。
- `←` / `→` 逐个移动，`↑` / `↓` 按当前可见数量跳转，`Tab` 前后移动，`Return` 确认，`Esc` 取消。
- 输入文字会静默跳到第一个匹配窗口，`Backspace` 删除搜索缓冲区字符；没有可见搜索框或过滤列表。通过菜单栏 **Show Switcher** 或 URL 打开时可直接输入；`⌘Tab` 路径松开 `⌘` 会先提交。
- 鼠标悬停会改变选中项，滚轮切换选择，点击卡片立即切换；点击条外区域取消。条外背景不压暗，面板仍是全屏透明点击层。
- 面板位于鼠标所在屏幕，横条水平居中并略高于屏幕中心（约 49–50%）。切换器打开期间，其他 `⌘` 组合键会被吞掉，不会发送到后台应用。

菜单栏菜单还提供：Setup & Permissions、各权限状态、Recheck Permissions、Preferences、Launch at Login、Reset Application Order、About、Quit。

## URL 命令

应用注册了 `hyperswitch-ng` scheme，可用于测试和脚本：

```bash
open "hyperswitch-ng://show"        # 打开切换器（松开 ⌘ 不会提交）
open "hyperswitch-ng://hide"        # 关闭切换器
open "hyperswitch-ng://snapshot"    # 将当前面板截图写到日志目录
open "hyperswitch-ng://preferences" # 打开设置
open "hyperswitch-ng://filters"     # 打开窗口筛选
open "hyperswitch-ng://setup"       # 打开权限引导
```

URL 由 `AppDelegate` 的 URL 处理入口响应，scheme 在 `Resources/Info.plist` 中声明。

## 设置

菜单栏 **Preferences…** 打开四页设置，结构对齐原版 0.3.10：

| 页面 | 设置 | 默认值 | 说明 |
| --- | --- | --- | --- |
| General | Run HyperSwitch in the background | 关闭 | 注册为登录项，并随登录启动；路径移动后可能需要重新开启 |
| General | all windows: 修饰键 + Tab | ⌘ Command | 控制全局窗口切换快捷键；关闭复选框可完全交还系统 |
| General | current app's windows: 修饰键 + § / ` | 开启，⌘ Command | `⌘\`` 只显示当前应用窗口 |
| General | Delay activation for | 60 ms | 松开快捷键后延迟激活窗口 |
| General | Show on Screen | Active Screen | Active Screen / Main Screen |
| General | Include windows from other spaces | 关闭 | 对应旧版同项；默认只列当前 Space |
| General | Include windows from other screens | 关闭 | 多显示器时只列当前屏幕窗口 |
| General | Show full size previews on hover | 关闭 | 本版本未实现，控件保留为禁用状态 |
| General | Use shift to cycle backwards | 开启 | 开启后单独按/按住 Shift 后退；关闭后 Shift 不参与反向切换 |
| App Switcher | Show window previews / delays / auto activate | — | 本版本固定使用窗口预览条；旧版的延迟、自动激活、默认窗口项保留为禁用展示 |
| Appearance | Thumbnail size | 176 pt | 120–240 pt，实时影响预览宽度 |
| Appearance | Quality | Medium | Low / Medium / High，对应最大 320 / 480 / 720 像素宽 |
| Appearance | Hide animation | None | None / Fade |
| Appearance | Show HyperSwitch in | menu bar | 可显示在 Dock 和/或菜单栏 |
| Appearance | Appearance | System Default | System / Dark / Light |
| Appearance | Show large app icons | 关闭 | 放大无缩略图时的应用图标 |
| About | Visit Homepage / Support / Restore Defaults | — | 版本、版权和恢复默认值；不包含 Sparkle 自动更新和匿名统计 |
| 菜单栏 → Window Filters… | Excluded applications | 空 | bundle ID，一行一个；也接受逗号、分号或空格分隔 |

设置保存在 `UserDefaults`（bundle ID `com.hyperswitch.ng`）。如需恢复默认值，可在 About 页点 **Restore Defaults**，或退出应用后执行：

```bash
defaults delete com.hyperswitch.ng
```

原版还有若干依赖旧架构或 Sparkle 的项（后台自动更新、匿名统计、完整 App Switcher 模式、窗口筛选独立窗口等）；本版本没有伪装实现，未支持的项会在界面中标注或保留为禁用状态。

## 架构摘要

```text
CGEventTap（独立线程）
    └─ 主线程 → SwitcherController
        ├─ WindowEnumerator：同步 CGWindowList + 前台/应用 MRU 排序
        ├─ SwitcherPanel / SwitcherView / WindowCardView：紧凑横向条
        └─ commit → WindowActivator：按需 AX + NSRunningApplication 激活

ThumbnailService：ScreenCaptureKit 异步抓取 → NSCache → 逐张回填
```

核心原则是**主线程只做快操作**：打开路径以 `CGWindowList` 和 `NSWorkspace` 的应用状态为主，不调用 Accessibility；缩略图在串行状态队列中调度，最多 4 个并发，带 5 秒 / 2 秒超时和缓存。完整的数据流、并发模型和文件地图见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

## 性能

在**本机 macOS 27.0.1** 上，预热后打开面板通常约 3–8 ms；应用刚启动后的第一次打开约 15–35 ms（窗口表面首次创建，受系统负载影响）。应用启动后会在后台预取当前可见窗口列表、应用图标和缩略图；启动后的第一次打开如果预取尚未完成，可能短暂显示应用图标占位，随后自动回填。面板显示不等待缩略图抓取。以上为本机测量，不构成对全部 macOS 27 环境的兼容性保证。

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

### macOS 26/27 适配

- 用 `SCScreenshotManager.captureImage` 替代旧截图 API（`CGWindowListCreateImage` 在 macOS 26 起运行时符号已移除）。
- 使用现代 `NSWorkspace` / `NSRunningApplication` API。
- 激活时优先用 `_AXUIElementGetWindow` 私有符号做窗口匹配；符号不可用时回退到“标题 + frame”，仍失败则至少激活所属应用。
- 构建脚本使用 ad-hoc 签名，适合本地使用。

## 验证记录

在本机 macOS 27.0.1（26A434）上构建与主要流程验证通过：连续 30 次 `⌘Tab`、10 次 `⌘\`` 当前应用切换、15 次显示/隐藏压力测试无崩溃；内存稳定在约 55–60 MB；一次缩略图自测抓取 8/8 个窗口成功，修复 `SCStreamConfiguration` 后回归无崩溃。四页设置、Window Filters、深浅主题、缩略图尺寸和菜单栏/权限入口均已手动打开检查。ad-hoc 重建可能改变代码哈希，TCC 可能需要重新授予辅助功能 / 屏幕录制权限。以上为本机验证，不构成对全部 macOS 27 环境的兼容性保证。

## 故障排查

**`⌘Tab` 完全没反应**

1. 确认辅助功能权限已开启，并在 Setup 窗口点 **Recheck**。
2. 退出并重新启动 HyperSwitch。事件 tap 在启动时创建；系统唤醒或切换用户会话后会自动重启。
3. 检查是否有其他切换器（旧版 HyperSwitch、AltTab 等）占用了快捷键。
4. 如果当前应用开启了 Secure Input（密码框、部分终端），事件 tap 收不到按键，macOS 可能回退到原生 `⌘Tab`；关闭该输入框或应用后 HyperSwitch 恢复接管。
5. 查看日志确认事件 tap 是否启动：

```bash
log stream --predicate 'subsystem == "com.hyperswitch.ng"' --info
```

**面板能打开，但没有缩略图**

- 检查屏幕录制权限；授权后必须重启应用。
- 刚启动后的第一次打开会显示应用图标占位，后台预取完成后自动回填。
- 部分窗口不允许 ScreenCaptureKit 共享（受 DRM 保护、特殊图层等），这类窗口只显示应用图标，属于预期行为。

**已经授权，应用仍显示 Not Granted**

- ad-hoc 签名每次重建都可能改变代码哈希，TCC 可能拒绝旧授权。移除应用后重新添加，或重置对应权限：

```bash
tccutil reset Accessibility com.hyperswitch.ng
tccutil reset ScreenCapture com.hyperswitch.ng
```

- 重置后重新启动应用，再完成一次授权。

**某个窗口找不到**

- 该窗口可能不是 layer 0、透明度为 0、尺寸过小，或属于被排除的系统应用。
- 检查 Preferences 中的排除列表，以及是否关闭了离屏窗口。
- 默认只显示当前可见窗口；最小化窗口需要开启 “Show windows on other Spaces and minimized windows”。

**日志位置**

```text
~/Library/Logs/HyperSwitch/HyperSwitch.log
~/Library/Logs/HyperSwitch/HyperSwitch.log.old
```

日志超过 1 MB 会轮换。`log stream` 能看到 os.Logger 输出，文件日志适合从 Finder 启动、没有终端的情况。

**诊断模式**

```bash
# 枚举窗口、抓取缩略图并写报告
open -n dist/HyperSwitch.app --args --self-test

# 打开面板并截图
open -n dist/HyperSwitch.app --args --ui-test
```

两者都会在结束时退出。`--self-test` 写入 `self-test.log` 和 `self-test-thumbnail.png`，`--ui-test` 写入 `self-test-panel.png`，文件都在 `~/Library/Logs/HyperSwitch/`。报告包含权限、事件 tap、窗口数量和窗口列表；没有屏幕录制权限时缩略图数量为 0。

## 已知限制

- 默认只显示当前屏幕、当前 Space 的可见窗口；最小化、其他 Space、其他屏幕的窗口需在 General 设置中开启对应选项。
- 单行条一次通常只显示约 7 个窗口，更多窗口靠滚动而非分页；没有网格视图、页码或可见搜索框；输入搜索只跳到第一个匹配，不显示过滤列表。
- 通过 `⌘Tab` 打开时，松开 `⌘` 会立即提交；要安静输入搜索，也可改用菜单栏 **Show Switcher** 或 `hyperswitch-ng://show`。
- Secure Input 开启时事件 tap 收不到按键，macOS 可能回退到原生 `⌘Tab`；应用有意保留系统快捷键，不提供 Carbon 热键兜底。
- 并非所有窗口都能被 ScreenCaptureKit 捕获；不可捕获时只显示应用图标占位。
- 受 Accessibility 限制，其他 Space / Stage Manager off-stage 的窗口可能只能激活所属应用，无法精确切到窗口。
- 使用 ad-hoc 签名，每次 `./build.sh` 重新构建后可能需要重新授予辅助功能 / 屏幕录制权限。
- 首次启动必须手动授权；没有自动更新、Sparkle 更新源、匿名统计和公证分发。
- 全局窗口快捷键的修饰键可选，但键固定为 Tab；当前应用快捷键固定为 `§ / \``，没有任意键录制。
- 原版 App Switcher 页的延迟激活、无窗口应用默认窗口、自动激活当前应用、App Switcher 图标模式等旧架构行为未实现，界面中保留为禁用项。
- “Show full size previews on hover”、背景颜色和模糊背景未实现；Appearance 页对背景相关项给出了说明。
- 切换器一次只在一个屏幕上显示（鼠标/主屏，可在 General 选择），不会同时在多屏铺开。
- 面板设置了 `sharingType = .none`，默认不会出现在系统截图/屏幕共享画面中；`--ui-test` 通过视图渲染生成面板截图。
- 仓库当前没有 XCTest target；提供 `--self-test` / `--ui-test` 诊断模式，验证仍以手动运行和日志为主。

## 与旧版 HyperSwitch 的关系

HyperSwitch 最初由 **Christian Baumgart（bahoom）** 开发。本项目是在原作者许可下进行的独立重写，使用相同的产品名称和交互理念，但**不包含旧版源代码**，也不是旧项目的官方延续。界面参考旧版 0.3.10 的紧凑横条布局；旧版的设计和名称归原作者所有，新代码以 MIT 许可证发布，详见 [LICENSE](LICENSE)。

## 许可证

新代码采用 MIT 许可证。你可以自由使用、修改、分发，但需保留版权声明和许可声明。HyperSwitch 名称及原版应用由 Christian Baumgart 创作；本项目仅以该名称说明来源和兼容目标。
