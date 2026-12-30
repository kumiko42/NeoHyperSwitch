<p align="center">
  <img src="docs/images/icon.png" width="112" alt="NeoHyperSwitch 图标">
</p>

<h1 align="center">NeoHyperSwitch</h1>

<p align="center">
  <b>轻巧的 <kbd>⌘</kbd> <kbd>Tab</kbd> 窗口切换器，给喜欢 HyperSwitch 的人。</b><br>
  只做切换窗口这一件事，适配最新的 macOS 27。
</p>

<p align="center"><b>简体中文</b> · <a href="README.en.md">English</a> · <a href="README.ja.md">日本語</a></p>

<p align="center">
  <img src="docs/images/demo.svg" width="820" alt="演示：按住 ⌘ 连按 Tab 挑选窗口，松开就切换；轻点一下 ⌘Tab 回到刚才的窗口">
</p>

## 为什么选它

增强 `⌘Tab` 的软件很多，功能也越加越多。NeoHyperSwitch 反过来，只把切换窗口做好。

- **轻**：应用只有 2 MB 左右，没有用任何第三方库，内存占用几十 MB。
- **没有多余的功能**：不管窗口布局，不加手势，没有账号、付费版和统计，也从不联网。
- **HyperSwitch 的手感**：同样紧凑的预览条，同样松手就切。原版早已停更，这里从头重写了一遍。
- **适配最新系统**：在 macOS 27 上开发，也每天在用；最低支持 macOS 14。

想要大量自定义选项，[AltTab](https://github.com/lwouis/alt-tab-macos) 更合适。只想让 `⌘Tab` 好用，就选这个。

## 用起来是这样

<table>
  <tr>
    <td width="50%"><img src="docs/images/recent.svg" alt="演示：连续轻点 ⌘Tab，在最近用的两个窗口之间来回切换"></td>
    <td width="50%"><img src="docs/images/grid.svg" alt="演示：窗口变多时，预览条自动排成两行、三行"></td>
  </tr>
  <tr>
    <td><b>轻点就回去</b><br>回到刚才用的那个窗口，哪怕同一个应用开了好几个。预览条不会闪出来。</td>
    <td><b>窗口多也不乱</b><br>一行放不下就自动换行。想按应用分组也可以。</td>
  </tr>
</table>

## 安装

需要 macOS 14 或更新版本，Apple 芯片和 Intel 都能用。

1. 到[下载页](https://github.com/kumiko42/spk-mac-neohyperswitch/releases/latest)下载 `NeoHyperSwitch-….zip`，解压后把应用拖进“应用程序”。
2. 第一次打开会被 macOS 拦下，因为应用没有经过苹果公证。到“系统设置 → 隐私与安全性”，点“仍要打开”。
3. 按提示允许两项权限：
   - **辅助功能**：用来接管 `⌘Tab` 和切换窗口，必须开启。
   - **屏幕录制**：用来生成窗口预览。不开也能切换，只是显示应用图标。

想自己构建的话，装好苹果的命令行工具后运行 `make install`，详见[开发说明](docs/DEVELOPMENT.md)。

## 按键

| 按键 | 作用 |
| --- | --- |
| 轻点 `⌘Tab` | 回到上一个窗口 |
| 按住 `⌘`，连按 `Tab` | 挑选窗口，松开 `⌘` 切换 |
| <code>⌘`</code> | 只看当前应用的窗口 |
| 挑选时直接打字母 | 跳到对应的窗口：`gc` 是 Google Chrome，`wx` 是微信 |
| 挑选时按 `Shift` | 往回退一个 |
| `Esc` | 取消 |

方向键和鼠标也都可以用。界面有中文、日文和英文。全部操作和设置见[使用说明](docs/GUIDE.md)。

## 更多

[使用说明](docs/GUIDE.md) · [故障排查](docs/TROUBLESHOOTING.md) · [更新日志](docs/CHANGELOG.md) · [开发说明](docs/DEVELOPMENT.md) · [架构](docs/ARCHITECTURE.md)

## 许可

[MIT](LICENSE)。灵感来自 Christian Baumgart 的 HyperSwitch；这是独立重写的项目，不含原版代码，也不是官方续作。
