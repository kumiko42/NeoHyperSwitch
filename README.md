<p align="center">
  <img src="docs/images/icon.png" width="112" alt="NeoHyperSwitch 图标">
</p>

<h1 align="center">NeoHyperSwitch</h1>

<p align="center">
  让 Mac 的 <kbd>⌘</kbd> <kbd>Tab</kbd> 直接切到<b>窗口</b>，而不只是应用。<br>
  <sub>A fast, per-window ⌘Tab switcher for macOS.</sub>
</p>

<p align="center">
  <img src="docs/images/demo.svg" width="820" alt="演示：按住 ⌘ 连按 Tab 挑选窗口，松开就切换；轻点一下 ⌘Tab 回到刚才的窗口">
</p>

## 为什么用它

系统自带的 `⌘Tab` 只认应用。开着两个浏览器窗口时，你没法直接切到想要的那一个。NeoHyperSwitch 把每个窗口单独列出来，还带预览图。

<table>
  <tr>
    <td width="50%"><img src="docs/images/recent.svg" alt="演示：连续轻点 ⌘Tab，在最近用的两个窗口之间来回切换"></td>
    <td width="50%"><img src="docs/images/grid.svg" alt="演示：窗口变多时，预览条自动排成两行、三行"></td>
  </tr>
  <tr>
    <td><b>轻点就回去</b><br>轻点一下 <code>⌘Tab</code>，回到刚才用的那个窗口，预览条不会闪出来。</td>
    <td><b>窗口多也不乱</b><br>一行放不下就自动换行。也可以改成按应用分组。</td>
  </tr>
</table>

- **快**：把窗口提到最前，中位数约 11 毫秒（开发者自己 Mac 上 2600 多次日常切换的记录）。
- **不容易失灵**：输密码时，或有应用占住键盘输入时，`⌘Tab` 照样能用。
- **不联网**：没有账号，没有统计。窗口预览只在本机生成。

## 安装

需要 macOS 14 或更新版本。目前要自己构建，先装好苹果的命令行工具（`xcode-select --install`），然后：

```bash
git clone https://github.com/kumiko42/spk-mac-neohyperswitch.git
cd spk-mac-neohyperswitch
make install
```

第一次打开时，按提示允许两项权限：

- **辅助功能**：用来接管 `⌘Tab` 和切换窗口，必须开启。
- **屏幕录制**：用来生成窗口预览。不开也能切换，只是显示应用图标。

> Releases 里的 1.0.0 是改名前的旧版，不包含上面这些功能。

## 按键

| 按键 | 作用 |
| --- | --- |
| 轻点 `⌘Tab` | 回到上一个窗口 |
| 按住 `⌘`，连按 `Tab` | 挑选窗口，松开 `⌘` 切换 |
| <code>⌘`</code> | 只看当前应用的窗口 |
| 挑选时按 `Shift` | 往回退一个 |
| `Esc` | 取消 |

方向键、鼠标和直接打字查找也都可以用，详见[使用说明](docs/GUIDE.md)。

## 更多

[使用说明](docs/GUIDE.md) · [故障排查](docs/TROUBLESHOOTING.md) · [更新日志](docs/CHANGELOG.md) · [开发说明](docs/DEVELOPMENT.md) · [架构](docs/ARCHITECTURE.md)

## 许可

[MIT](LICENSE)。灵感来自 Christian Baumgart 的 HyperSwitch；这是独立重写的项目，不含原版代码，也不是官方续作。
