<p align="center">
  <img src="docs/images/icon.png" width="112" alt="NeoHyperSwitch のアイコン">
</p>

<h1 align="center">NeoHyperSwitch</h1>

<p align="center">
  <b>HyperSwitch が好きだった人のための、軽い <kbd>⌘</kbd> <kbd>Tab</kbd> ウインドウ切り替えツール。</b><br>
  ウインドウの切り替えだけに絞り、最新の macOS 27 に対応しています。
</p>

<p align="center"><a href="README.md">简体中文</a> · <a href="README.en.md">English</a> · <b>日本語</b></p>

<p align="center">
  <img src="docs/images/demo.ja.svg" width="820" alt="デモ：⌘ を押したまま Tab で選び、離すと切り替え。⌘Tab を軽く押すと直前のウインドウへ戻る">
</p>

## 選ぶ理由

`⌘Tab` を強化するアプリはたくさんあり、機能も増え続けています。NeoHyperSwitch はその逆で、切り替えだけをきちんと作りました。

- **軽い**：アプリは約 2 MB。外部ライブラリは使わず、メモリの使用量は数十 MB です。
- **余計な機能がない**：ウインドウ配置もジェスチャーも、アカウントも有料版も統計もありません。ネットワークにも接続しません。
- **HyperSwitch の手触り**：同じようにコンパクトなプレビューで、離せば切り替わります。元のアプリは更新が止まって久しいため、一から書き直しました。
- **最新の macOS に対応**：macOS 27 で開発し、毎日使っています。macOS 14 以降で動きます。

細かくカスタマイズしたいなら [AltTab](https://github.com/lwouis/alt-tab-macos) が向いています。`⌘Tab` が快適になればいい、という人はこちらをどうぞ。

## 使用イメージ

<table>
  <tr>
    <td width="50%"><img src="docs/images/recent.ja.svg" alt="デモ：⌘Tab を軽く押すたびに、直前の 2 つのウインドウを行き来する"></td>
    <td width="50%"><img src="docs/images/grid.ja.svg" alt="デモ：ウインドウが増えると、プレビューが 2 行、3 行に並ぶ"></td>
  </tr>
  <tr>
    <td><b>軽く押せば戻る</b><br>同じアプリでいくつ開いていても、さっきまで使っていたウインドウに戻ります。パネルはちらつきません。</td>
    <td><b>たくさん開いても見やすい</b><br>1 行に収まらなければ自動で折り返します。アプリごとにまとめることもできます。</td>
  </tr>
</table>

## インストール

macOS 14 以降が必要です。Apple シリコンと Intel の両方で動きます。

1. [ダウンロードページ](https://github.com/kumiko42/spk-mac-neohyperswitch/releases/latest)から `NeoHyperSwitch-….zip` を入手し、展開したアプリを「アプリケーション」フォルダに入れます。
2. Apple の公証を受けていないため、最初は macOS に止められます。「システム設定 → プライバシーとセキュリティ」で「このまま開く」を押してください。
3. 案内に従って 2 つの権限を許可します。
   - **アクセシビリティ**：`⌘Tab` を受け取り、ウインドウを切り替えるために必須です。
   - **画面収録**：プレビューを作るために使います。許可しなくても切り替えられますが、アプリのアイコンだけになります。

自分でビルドする場合は、Apple のコマンドラインツールを入れて `make install` を実行してください。

## キー

| キー | 動作 |
| --- | --- |
| `⌘Tab` を軽く押す | 直前のウインドウに戻る |
| `⌘` を押したまま `Tab` | ウインドウを選び、`⌘` を離すと切り替え |
| <code>⌘`</code> | 使用中のアプリのウインドウだけ |
| 選んでいるときに文字を打つ | 頭文字でウインドウへ移動。`gc` なら Google Chrome |
| 選んでいるときに `Shift` | 1 つ戻る |
| `Esc` | キャンセル |

矢印キーとマウスも使えます。画面は日本語、中国語、英語に対応しています。すべての操作と設定は[使い方](docs/GUIDE.ja.md)にまとめました。

## もっと詳しく

[使い方](docs/GUIDE.ja.md) · 中国語：[トラブルシューティング](docs/TROUBLESHOOTING.md) · [更新履歴](docs/CHANGELOG.md) · [開発](docs/DEVELOPMENT.md) · [構成](docs/ARCHITECTURE.md)

## ライセンス

[MIT](LICENSE)。Christian Baumgart 氏の HyperSwitch に着想を得ています。独自に書き直したもので、元のコードは含まず、公式の後継でもありません。
