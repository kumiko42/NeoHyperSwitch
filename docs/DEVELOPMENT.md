# 开发说明

代码结构和数据流见[架构](ARCHITECTURE.md)。

## 构建与安装

需要 macOS 14 或更新版本，以及带 Swift 6 的 Xcode Command Line Tools，不需要完整的 Xcode。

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
make test    # 运行单元测试（窗口次序、打字查找、预览布局、界面翻译），不需要系统权限
make self-test    # 构建并运行 --self-test，输出 ~/Library/Logs/NeoHyperSwitch/self-test.log
make switch-test  # 构建并在最近两个窗口间真实切换几次，检查结果（约 6 秒，期间不要操作键盘）
make icon    # 重新生成 Resources/NeoHyperSwitch.icns
make clean   # 删除 .build、.build-codex 和 dist

swift Scripts/make-icon.swift   # 直接运行图标脚本
```

应用图标由 `swift Scripts/make-icon.swift` 生成到 `Resources/NeoHyperSwitch.icns`，脚本按 824pt 圆角方形、1024 画布的 macOS 26/27 图标网格绘制；`build.sh` 会自动复制进应用包。

## 签名与权限

macOS 的辅助功能 / 屏幕录制权限（TCC）绑定到应用签名中的 **designated requirement**，不是简单的应用名或路径。旧的 ad-hoc 签名（`codesign -s -`）没有证书，requirement 只能落在代码哈希（cdhash）上；每次构建哈希都变，系统就把它当成一个全新应用，所以每次更新都要重新授权。

现在 `build.sh` 会自动调用 `Scripts/setup-signing.sh`，在本机创建一次自签名的 **NeoHyperSwitch Local Signing** 身份，并用它给每次构建签名：

- 身份放在独立钥匙串 `~/Library/Application Support/NeoHyperSwitch/Signing/signing.keychain-db`，随机密码写在同目录的 mode 600 文件里；不写入登录钥匙串，也不修改钥匙串搜索列表和信任设置，构建时不会弹密码框。
- designated requirement 变成 `identifier "io.github.kumiko42.neohyperswitch" and certificate leaf = H"…"`，多次构建完全一致，TCC 授权因此能保留。
- 安装后需要授权一次；之后覆盖安装、重新构建都不会再要求授权。
- 删除 `~/Library/Application Support/NeoHyperSwitch/Signing/` 会生成新证书，权限需要再授权一次。
- `SIGN_IDENTITY="Apple Development: …" ./build.sh` 可改用真实证书；`ADHOC=1 ./build.sh` 强制退回 ad-hoc 签名（用于排查，不保留权限）。

## 自动构建和发布

`.github/workflows/build.yml` 在每次推送到 `main`、每个 Pull Request 和手动触发时运行测试，再构建同时支持 Apple 芯片和 Intel 的应用，安装包放在该次运行页面的 Artifacts 里。

发布新版本：

1. 改 `Resources/Info.plist` 里的 `CFBundleShortVersionString` 和 `CFBundleVersion`。
2. 把 `docs/CHANGELOG.md` 的 `[Unreleased]` 改成 `## [版本号] - 日期`，这一节会成为发布说明。
3. 合并到 `main` 后推送标签，例如 `git tag v2.1.0 && git push origin v2.1.0`。标签和 `Info.plist` 的版本不一致，或更新日志里没有这个版本，构建会直接失败。

下载版用单独的自签名证书 **NeoHyperSwitch Release Signing** 签名，和本机构建用的证书不同。证书以加密的仓库 Secret 保存（`RELEASE_CERT_P12` 和 `RELEASE_CERT_PASSWORD`），只在构建步骤里可见，Pull Request 拿不到，改用 ad-hoc 签名。这张证书不能换：换了以后，所有用户更新时都要重新授权。

本机构建和下载版的签名不同，在同一台 Mac 上互相替换时需要重新授权一次。

本地生成同样的安装包：`UNIVERSAL=1 ./build.sh`。

## 界面文字

代码里用 `tr("English text")`，英文原文就是键，译文在 `Resources/zh-Hans.lproj` 和 `Resources/ja.lproj` 的 `Localizable.strings`。`make test` 会检查有没有漏译、多余的译文和对不上的占位符。

## 公证

对外分发到其他 Mac 仍应使用 Developer ID 证书并做公证（notarization）；本项目当前没有做这一步。

## 诊断模式

```bash
# 枚举窗口、抓取缩略图并写报告
open -n dist/NeoHyperSwitch.app --args --self-test

# 连按几次 ⌘Tab，检查是否在最近两个窗口间来回切换
open -n dist/NeoHyperSwitch.app --args --switch-test

# 打开面板并截图
open -n dist/NeoHyperSwitch.app --args --ui-test
```

三者都会在结束时退出。`--switch-test` 写入 `switch-test.log`。`--self-test` 写入 `self-test.log` 和 `self-test-thumbnail.png`，`--ui-test` 写入 `self-test-panel.png`，文件都在 `~/Library/Logs/NeoHyperSwitch/`。报告包含权限、事件 tap、SkyLight 是否可用、窗口数量和窗口列表；没有屏幕录制权限时缩略图数量为 0。

## 性能

在**本机 macOS 27.0.1** 上，预热后打开面板通常约 3–8 ms；应用刚启动后的第一次打开约 15–35 ms（窗口表面首次创建，受系统负载影响）。快速 `⌘Tab` 不显示面板，只提交选择，因此没有首帧绘制成本。应用启动后会在后台预取当前可见窗口列表、应用图标和缩略图；启动后的第一次打开如果预取尚未完成，可能短暂显示应用图标占位，随后自动回填。面板显示不等待缩略图抓取。

2.0 还去掉了松开 `⌘` 后的人为激活延迟，并用 SkyLight 把“选中窗口到最前”合并成一次 WindowServer 事务；应用顺序查询也不再对每个记住的应用调用一次 `runningApplications(withBundleIdentifier:)`。以上为本机测量，不构成对全部 macOS 27 环境的兼容性保证。

用旧版日志统计的 2627 次日常切换里，把窗口提到最前的中位数是 10.8 ms，95% 在 22.5 ms 以内；包含后续 Accessibility 收尾的总耗时中位数是 66 ms，这部分不影响看到窗口的时间。
