<div align="center">

<img src="docs/images/icon.png" width="112" alt="">

# Claude Panel

**All your Claude Code sessions in one Mac window.**<br>
See which one is waiting for you, click it, answer.

![macOS 15+](https://img.shields.io/badge/macOS-15%2B-black)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138)

<img src="docs/images/panel.png" width="900" alt="The panel: sessions, projects and history on the left, a terminal with Claude Code on the right">

<sub>The real app with made-up projects.</sub>

</div>

## Why

Run Claude Code in several projects at once, and soon one of them has been sitting there for ten minutes, asking whether it may run the tests. Claude Panel puts such sessions at the top of the list, in orange.

## What it does

- **Shows who needs you.** Every running session is under *Waiting for you* or *Working*, with its title, folder and Claude's last words.
- **Has the terminal inside.** Click a project, and `claude` starts in a new tab. The current git branch is shown above it.
- **Finds your projects.** Everything in `~/projects` is listed by itself. Add any other folder with the **Folder** button.
- **Remembers old conversations.** Search the history, click one to continue it, or move it to the Trash.
- **Shows your limits.** The 5-hour and 7-day usage of each account, and when it resets. The bar turns orange at 80% and red at 95%.
- **Works with several accounts.** Projects are grouped by the account they use, under names you choose.

In the toolbar:

| Button | What it does |
| --- | --- |
| **Pin** | Keeps the window above all others |
| **Caffeinate** | Keeps the Mac from falling asleep while Claude works |
| **Show mode** | Hides session titles, Claude's words, paths, branches, limits and history, for when you share your screen |
| **Accounts** | Lets you name your accounts |

Your own folder and account names stay visible in show mode, and so does whatever is in the terminal.

## Install

You need macOS 15 or later, Xcode with Swift 6, [Claude Code](https://code.claude.com/docs) and [claude-swap](https://github.com/realiti4/claude-swap), installed so that `~/.local/bin/cswap` exists. Accounts, limits and the automatic project list come from claude-swap. Without it you can still add folders by hand, but the panel will show an error at the top.

```sh
git clone https://github.com/alphaoflogic-ua/claude-panel.git
cd claude-panel
scripts/bundle.sh
open "build/Claude Panel.app"
```

To keep the app, move it from `build` to your Applications folder.

If you use [Ghostty](https://ghostty.org), the terminal takes its font and colors from your Ghostty settings.

## Shortcuts

| Keys | Action |
| --- | --- |
| <kbd>⌘</kbd> <kbd>T</kbd> | New shell tab in the same folder |
| <kbd>⌘</kbd> <kbd>W</kbd> | Close the tab |
| <kbd>⌘</kbd> <kbd>1</kbd> … <kbd>9</kbd> | Go to a tab |

Right-click a project to start another session in it or to rename it.

## Your data

- The panel makes no network requests of its own. Limits come from claude-swap, and Claude Code talks to its servers as usual.
- It never reads your Claude tokens or the Keychain. To start a session, it types `claude` into your shell, just as you would.
- It reads the session files Claude Code keeps on your Mac and makes no copies of them.
- Account emails appear only in the Accounts window. The panel's own settings are in `~/Library/Application Support/claude-panel/config.json`.

## Good to know

- Sessions started in another terminal are listed too, but the panel can't open them.
- Quitting the app ends the sessions inside it. It asks first, and you can continue them later from the history.
- The panel relies on Claude Code's own files, so an update of Claude Code may break something until the panel catches up.

## Development

```sh
swift build
swift test
```

`ClaudePanelCore` holds the logic and `ClaudePanel` the windows. The terminal is [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).

## License

[MIT](LICENSE)

---

<sub>A personal project, not affiliated with Anthropic.</sub>
