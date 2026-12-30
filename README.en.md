<p align="center">
  <img src="docs/images/icon.png" width="112" alt="NeoHyperSwitch icon">
</p>

<h1 align="center">NeoHyperSwitch</h1>

<p align="center">
  <b>A lightweight <kbd>⌘</kbd> <kbd>Tab</kbd> window switcher for people who miss HyperSwitch.</b><br>
  It switches windows and does nothing else. Ready for macOS 27.
</p>

<p align="center"><a href="README.md">简体中文</a> · <b>English</b> · <a href="README.ja.md">日本語</a></p>

<p align="center">
  <img src="docs/images/demo.en.svg" width="820" alt="Demo: hold ⌘ and tap Tab to pick a window, let go to switch; tap ⌘Tab to go back">
</p>

## Why this one

There are many `⌘Tab` replacements, and they keep growing. NeoHyperSwitch goes the other way and just gets switching right.

- **Light:** the app is about 2 MB, has no third-party dependencies and uses a few dozen MB of memory.
- **No extras:** no window layouts, no gestures, no account, no paid tier, no analytics. It never goes online.
- **Feels like HyperSwitch:** the same compact strip of previews, the same switch on release. The original is long abandoned; this is written from scratch.
- **Up to date:** built and used every day on macOS 27. macOS 14 is the minimum.

If you want lots of options, [AltTab](https://github.com/lwouis/alt-tab-macos) suits you better. If you just want `⌘Tab` to work well, take this one.

## What it looks like

<table>
  <tr>
    <td width="50%"><img src="docs/images/recent.en.svg" alt="Demo: tapping ⌘Tab toggles between the two most recent windows"></td>
    <td width="50%"><img src="docs/images/grid.en.svg" alt="Demo: with more windows the strip wraps into two and three rows"></td>
  </tr>
  <tr>
    <td><b>Tap to go back</b><br>To the very window you just used, even if that app has several open. Nothing flashes on screen.</td>
    <td><b>Many windows, no mess</b><br>The strip wraps when a row is full. Grouping by app is there if you like it.</td>
  </tr>
</table>

## Install

Requires macOS 14 or later, on Apple silicon or Intel.

1. Get `NeoHyperSwitch-….zip` from the [download page](https://github.com/kumiko42/spk-mac-neohyperswitch/releases/latest), unzip it and drag the app into Applications.
2. macOS blocks the first launch because the app is not notarized by Apple. Go to System Settings → Privacy & Security and click **Open Anyway**.
3. Allow two permissions when asked:
   - **Accessibility** takes over `⌘Tab` and switches windows. Required.
   - **Screen Recording** makes the previews. Without it you see app icons instead.

To build it yourself, install Apple’s command line tools and run `make install`.

## Keys

| Keys | Action |
| --- | --- |
| Tap `⌘Tab` | Back to the last window |
| Hold `⌘`, press `Tab` | Pick a window; let go of `⌘` to switch |
| <code>⌘`</code> | Only the current app’s windows |
| Type while picking | Jump to a window by its initials: `gc` is Google Chrome |
| `Shift` while picking | One step back |
| `Esc` | Cancel |

Arrow keys and the mouse work too. The interface comes in English, Chinese and Japanese. Everything is covered in the [guide](docs/GUIDE.en.md).

## More

[Guide](docs/GUIDE.en.md) · In Chinese: [Troubleshooting](docs/TROUBLESHOOTING.md) · [Changelog](docs/CHANGELOG.md) · [Development](docs/DEVELOPMENT.md) · [Architecture](docs/ARCHITECTURE.md)

## License

[MIT](LICENSE). Inspired by HyperSwitch by Christian Baumgart. This is an independent rewrite: it contains none of the original code and is not an official successor.
