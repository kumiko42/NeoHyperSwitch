#!/bin/bash
# Prints the GitHub release text for a version: how to install, then that
# version's section of docs/CHANGELOG.md. Fails if there is no such section.
#
# usage: release-notes.sh 2.1.0
set -euo pipefail
cd "$(dirname "$0")/.."

CHANGES="$(awk -v heading="## [$1]" '
    index($0, heading) == 1 { found = 1; next }
    found && /^## \[/ { exit }
    found { print }
' docs/CHANGELOG.md)"
if [[ -z "${CHANGES//[[:space:]]/}" ]]; then
    echo "error: docs/CHANGELOG.md has no section for $1" >&2
    exit 1
fi

cat <<EOF
## 安装

1. 下载下面的 \`NeoHyperSwitch-$1.zip\`，解压后把应用拖进“应用程序”。
2. 第一次打开会被 macOS 拦下，因为应用没有经过苹果公证。到“系统设置 → 隐私与安全性”，点“仍要打开”。
3. 按提示允许“辅助功能”和“屏幕录制”。以后更新不用重新授权。

需要 macOS 14 或更新版本，Apple 芯片和 Intel 都能用。

**English:** unzip, drag the app into Applications, then allow it under System Settings → Privacy & Security → Open Anyway. See the [README](https://github.com/kumiko42/spk-mac-neohyperswitch/blob/main/README.en.md).

**日本語:** 展開したアプリを「アプリケーション」に入れ、「システム設定 → プライバシーとセキュリティ」で「このまま開く」を押します。[README](https://github.com/kumiko42/spk-mac-neohyperswitch/blob/main/README.ja.md)
$CHANGES
EOF
