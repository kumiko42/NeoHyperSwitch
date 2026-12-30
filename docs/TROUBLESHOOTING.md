# 故障排查与已知限制

## 故障排查

**`⌘Tab` 完全没反应**

1. 确认辅助功能权限已开启，并在 Setup 窗口或 Permissions 页点 **Recheck**。
2. 退出并重新启动 NeoHyperSwitch。事件 tap 在启动时创建；系统唤醒或切换用户会话后会自动重启。
3. 检查是否有其他切换器（旧版 HyperSwitch、HyperSwitch NG、AltTab 等）占用了快捷键；两个切换器同时运行会互相抢事件。
4. 有应用占用 Secure Input（密码框、部分终端，或 Chrome 失焦后没释放）时，应用会自动改用备用快捷键，`⌘Tab` 应当照常可用；这时输入文字搜索不可用。日志里会写明是哪个应用占用。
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

还是不行的话，可以跑一次[诊断](DEVELOPMENT.md#诊断模式)，把报告附在 Issue 里。报告里有窗口标题，发出前请先看一遍。

## 已知限制

- 默认只显示当前屏幕、当前 Space 的可见窗口；最小化、其他 Space、其他屏幕的窗口需在 Windows 页开启对应选项。
- 窗口多到屏幕放不下时按整行滚动，没有页码或可见搜索框；输入搜索只跳到第一个匹配，不显示过滤列表。
- 用于快速切换的 pending 阶段依赖松开 `⌘` 的事件；如果系统在极短时间内丢弃了该事件，`0.02s` 轮询会兜底提交，但极端情况下仍可能多显示一次面板。
- Secure Input 开启时事件 tap 收不到按键，应用会临时关闭系统 `⌘Tab` 并改用 Carbon 热键；这期间能切换、用方向键、`Return` 和 `Esc`，但不能输入文字搜索。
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
