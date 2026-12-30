<p align="right"><a href="GUIDE.md">简体中文</a> · <b>English</b> · <a href="GUIDE.ja.md">日本語</a></p>

# NeoHyperSwitch Guide

- [First launch](#first-launch)
- [Switching windows](#switching-windows)
- [Type to find](#type-to-find)
- [Keys and mouse](#keys-and-mouse)
- [Settings](#settings)
- [Menu bar](#menu-bar)
- [Updating](#updating)
- [How do I…](#how-do-i)
- [Troubleshooting](#troubleshooting)
- [Control by URL](#control-by-url)
- [Privacy](#privacy)
- [Uninstalling](#uninstalling)

## First launch

The Setup window opens the first time. Click **Open Settings…** next to each item and turn NeoHyperSwitch on:

| Permission | Needed? | What for |
| --- | --- | --- |
| Accessibility | Yes | Takes over `⌘Tab` and brings the chosen window to the front |
| Screen Recording | Recommended | Window previews. Without it you still switch, but see app icons only |
| Input Monitoring | Usually not | Helps on some older systems |

macOS may ask for Touch ID or your password. Then go back to Setup and click **Recheck**. If `⌘Tab` still does nothing, click **Relaunch NeoHyperSwitch**.

Later updates from the same source do not ask for permissions again.

## Switching windows

**Go back to the last window:** tap `⌘Tab`. No panel appears, you are simply there. Tap again to return.

**Pick from all windows:** hold `⌘` and press `Tab`. Keep pressing `Tab` to move on, and let go of `⌘` to switch.

**Only the current app’s windows:** hold `⌘` and press `` ` `` (the key above `Tab`). It works just like `⌘Tab`.

**Changed your mind:** press `Esc` before you let go of `⌘`, or click outside the panel.

Windows are ordered by when you last used them, each on its own. If you have two browser windows and switch from one of them to Notes, a tap on `⌘Tab` takes you back to that same browser window, not the other one.

## Type to find

With many windows open this beats stepping through them. Hold `⌘` and press `Tab`. Once the panel is there, **keep holding `⌘`** and type. The selection jumps, and you switch when you let go of `⌘`.

- **Initials:** `gc` finds Google Chrome.
- **Any word:** `chrome` works too, and so does the beginning of any word in a window’s title.
- **Chinese names by pinyin:** `wx` and `weixin` both find 微信.
- **The same letter again** goes through the windows that match it.
- **To go to another window,** just type its letters. There is no need to wait: `q` goes to QQ, `k` right after it to Kazumi.
- A letter that matches nothing beeps and is ignored. After a pause of about a second you start over; `Delete` removes a letter.

There is no text field, only the selection moves. App names count before titles, and the window you are in comes last. It does not matter which input method is active.

## Keys and mouse

While the panel is open:

| Action | Result |
| --- | --- |
| `Tab` or `` ` `` | Next window |
| `Shift` | Previous window; hold it to keep going back |
| `←` `→` | Previous, next |
| `↑` `↓` | Row above, row below |
| Type letters | Jump to a matching window, see [Type to find](#type-to-find) |
| `Return`, or release `⌘` | Switch to the selected window |
| `Esc` | Cancel |
| Point at a preview | Select it |
| Click a preview | Switch right away |
| Scroll | Move back and forth |
| Click outside the panel | Cancel |

`Shift+⌘Tab` starts from the last window and goes backwards. While the panel is open, other `⌘` shortcuts do not reach the app behind it, so a stray `⌘W` or `⌘Q` does no harm.

## Settings

Choose **Preferences…** from the menu bar icon. If the icon is hidden, open NeoHyperSwitch again. Changes apply immediately.

### General

| Setting | Default | Notes |
| --- | --- | --- |
| Language | System Default | 简体中文, English, 日本語 |
| Launch at login | Off | |
| All windows | On, `⌘` + Tab | `⌃` or `⌥` also work. Turn it off to give `⌘Tab` back to macOS |
| Current app’s windows | On, `⌘` + `` ` `` | `⌃` or `⌥` also work |
| Show switcher after | 120 ms | Let go sooner and you switch without seeing the panel. 0 always shows it |
| Show on | Active Screen | With several displays: the one with the pointer, or always the main one |
| Press Shift to cycle backwards | On | |
| Show icon in menu bar | On | |
| Show icon in Dock | Off | |

### Windows

| Setting | Default | Notes |
| --- | --- | --- |
| List windows by | Most recent window | **Most recent window** orders every window on its own. **App (grouped)** keeps an app’s windows together |
| Include minimized windows | Off | They come last and are restored when chosen. A quick `⌘Tab` never brings them back |
| Include windows from other Spaces and hidden apps | Off | Closed windows and helper windows that apps keep hidden are left out |
| Include windows from other displays | Off | By default you only see windows on the display the panel opens on |
| Include all windows that Mission Control shows | On | Adds background apps, titled dialogs and floating panels |
| Hide transparent overlay windows | Off | Some background tools cover the screen with an invisible window, which shows up as an empty card. This removes it |
| Excluded apps | None | Click **+** to choose an app whose windows you never want to see |

### Appearance

| Setting | Default | Notes |
| --- | --- | --- |
| Thumbnail size | 176 pt | 120 to 240 |
| Quality | Medium | Higher is sharper but slower |
| App icon on previews | Medium | None, Small, Medium, Large |
| Show large app icons while previews load | Off | |
| Theme | System Default | Dark, Light |
| Hide animation | None | Or Fade |

### Permissions and About

**Permissions** shows the state of all three and links to System Settings. **About** has the version, **Check for Updates…**, a link to report issues and **Restore Defaults…**, which leaves permissions and launch at login alone.

## Menu bar

The menu opens the switcher, Preferences and Setup, toggles launch at login, and quits.

**Reset Window Order** forgets what you used when and starts over from the way windows are stacked now.

An exclamation mark on the icon means a permission is missing.

## Updating

NeoHyperSwitch never goes online, so it cannot tell you about new versions. **Check for Updates…**, in the menu and under Preferences → About, opens the download page in your browser, where you can compare the version number.

To update, quit the app and replace the one in Applications with the new download. Your settings and permissions stay.

To be notified of new versions, choose **Watch → Custom → Releases** on the GitHub page.

## How do I…

- **Keep an app out of the list?** Preferences → Windows → Excluded apps, click **+**.
- **Get rid of a card that is always empty?** Preferences → Windows, tick **Hide transparent overlay windows**.
- **See minimized windows?** Preferences → Windows, tick **Include minimized windows**.
- **Keep each app’s windows together?** Preferences → Windows → List windows by, choose **App (grouped)**.
- **Always see the panel?** Preferences → General, set **Show switcher after** to 0.
- **Hide the menu bar icon?** Preferences → General, untick **Show icon in menu bar**. Open the app again to get back to Preferences.

## Troubleshooting

**`⌘Tab` does nothing.** Check that Accessibility says “Granted” under Preferences → Permissions, and that AltTab, the original HyperSwitch or a similar app is not running as well. Then quit and reopen NeoHyperSwitch.

**The switch is on in System Settings, but it says “Not Granted” here.** Select NeoHyperSwitch in the list in System Settings, remove it with **−**, and add it again.

**Icons only, no previews.** Turn on Screen Recording, then reopen the app. Copy-protected video can never be captured. Apps like Steam stop drawing while they are covered; they get a preview once you have switched to them.

**Does it work in password fields?** Yes, but macOS hides key presses there, so typing to search does not.

There is a longer [troubleshooting page](TROUBLESHOOTING.md) in Chinese.

## Control by URL

Open these from Terminal, Shortcuts or any automation tool:

```bash
open "neohyperswitch://show"        # open the panel; Return or a click switches
open "neohyperswitch://hide"        # close the panel
open "neohyperswitch://preferences" # open Preferences
open "neohyperswitch://filters"     # open Preferences → Windows
open "neohyperswitch://setup"       # open Setup
```

## Privacy

NeoHyperSwitch never goes online and collects nothing. Previews stay in memory and are gone when you quit. The log in `~/Library/Logs/NeoHyperSwitch/` contains no window titles and no key presses.

## Uninstalling

1. Quit NeoHyperSwitch from the menu bar and move it from Applications to the Trash.
2. In System Settings → Privacy & Security, remove it from Accessibility and Screen Recording.
3. To delete its settings and logs as well, run these in Terminal:

```bash
defaults delete io.github.kumiko42.neohyperswitch
```

```bash
rm -r ~/Library/Logs/NeoHyperSwitch
```
