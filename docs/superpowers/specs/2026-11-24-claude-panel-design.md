# claude-panel: design

Approved by the owner on 2026-11-24, including Swift. The account display names requirement was added by the owner in the same message.

## Owner's requirement, 2026-11-24 (overrides everything below)

- One single window. No separate Ghostty window.
- Left: a vertical panel with quick-access folder paths, grouped by account.
- Right: the terminal, the rest of the window. The owner wants Ghostty, but agreed to try SwiftTerm 1.99.3 first (2026-11-24). Font, colors and theme come from the Ghostty config. libghostty stays an option.
- Light and dark (2026-11-25): the terminal follows the macOS appearance, open tabs included. Dark uses the Ghostty config as is. Light uses the `light:` theme from the config or, without one, Ghostty's `Monokai Pro Light`; `background`, `foreground` and `palette` set in the config itself apply only to dark.
- Click a folder: show the session already running from it, or start a new one there.
- cswap picks the account under the hood, through the owner's `claude` function.
- Sessions inside the window end when the app quits; it asks first. A session running outside the window still shows up; a click on it says that it runs outside the panel.
- Ghostty is no longer used for sessions (2026-11-25): the code that focused and opened Ghostty tabs was removed. Only its config and theme files are still read. The parts below about Ghostty tabs and AppleScript are history.
- History (2026-11-24): a block at the bottom of the left panel, a third of its height, with its own scroll and search. It lists every saved dialog that is not running, straight from `~/.claude/projects`; the panel keeps no copy and no hidden list. A click types `claude --resume <id>`. A visible button on each row deletes the dialog after a confirmation: the transcript and its own folder go to the macOS Trash, the project's `memory` stays. Hidden in show mode.
- Usage limits (approved 2026-11-25): under each account's name, also when the group is collapsed, the 5-hour and 7-day limits: used percent, bar, time to the reset. Orange from 80%, red from 95%. The tooltip has exact reset times, limits of single models and when it was measured. Numbers come from the `cswap list --json` call the panel already makes, with no extra requests and no token access. When cswap has no recent numbers, its last known ones are dimmed; with none, "usage unavailable". After a reset the old percent is replaced by a dash. Accounts without folders are listed too. Show mode hides usage and accounts without folders. Approaches: a separate block or a toolbar menu would repeat the account names or need a click, so the group header was picked.

## Why

With several Claude Code tabs open it is easy to lose track of which session is which and which one waits for an answer. Typing `cd` and relative paths for every new session is annoying.

## What

A separate narrow window next to Ghostty, one column:

1. **Waiting for you**: `waiting` sessions first and highlighted, then `idle`.
2. **Working**: `busy` and `shell` sessions, and any status the panel does not know.
3. **New session**: folder bookmarks and a "+ folder" button.

- Session card: name, folder, account display name, status, last Claude phrase.
- Click a session: Ghostty comes forward on its tab. Nothing is launched.
- Click a bookmark: new Ghostty tab in that folder with `claude` typed into the owner's normal shell. The panel does not choose the account; the owner's `claude` function does.
- "Always on top" toggle.
- Closing the panel does not affect sessions.

## Account display names

The owner shares the screen and does not want viewers to learn about the other accounts. Accounts can be renamed in a separate settings window, which shows the email so the owner can tell accounts apart. The main window shows only the chosen names, never emails or organization names.

Builder's call: names are stored in the panel's own local file outside the repo. Until an account is named, show a neutral "Account N".

Show mode (owner's decision, 2026-11-24): a toggle. When on, a card shows the bookmark name instead of the path ("Folder" if there is no bookmark), and the session name and last phrase are hidden. When off, everything is visible.

Not covered: `cswap run` prints the account email in the terminal at launch. That happens in Ghostty, outside the panel.

## How

- Swift / SwiftUI `.app`, macOS only.
- Sessions: every 2 seconds read `<pid>.json` from `~/.claude/sessions/` and from `~/.claude-swap-backup/sessions/<num>-<email-slug>/sessions/`. Read no other file in those folders. Check that the pid is alive and its start time matches `procStart` (UTC).
- Account: the profile folder's leading number. `~/.claude` is the active account from `cswap list --json`. Profile folder names contain an email: take the number, never show or log the rest.
- Last phrase: from the session transcript, no model calls.
- Ghostty: AppleScript (`new tab` with `initial working directory` and `initial input`, `focus`). macOS asks for Automation permission once.
- Bookmarks: local JSON.

### Known facts

- `claude agents --json` took 0.15 s. Fields seen: `pid`, `cwd`, `kind`, `startedAt`, `sessionId`, `name`, `status`.
- It returns interactive sessions too, not only background ones.
- `~/.claude/sessions/<pid>.json` has similar data. The `.key` files next to it are off limits.
- In the owner's zsh, `claude` is a function calling `cswap run -- "$@"`. A GUI app does not inherit it or the shell `PATH`; use absolute paths.
- A folder without a `cswap map` entry uses the default account.
- `cswap run` is marked experimental. `cswap list --json` returns `number`, `email`, `alias`, `organizationName`, `active` and usage fields.

## Risks checked on 2026-11-24

1. **Status: resolved.** Seen live: `busy`, `waiting` (`waitingFor: "input needed"`), `idle`, `shell`. The binary lists exactly these four. `claude agents --json` reported `busy` while the file said `shell`.
2. **Two tabs in one folder: resolved with a fallback.** Ghostty gives no tty or pid. Match the tab title, without its leading status glyph, to the transcript's `ai-title` (2 of 2 sessions matched). If there is not exactly one match, write a short marker to the session's tty as the title, find the terminal, put the old title back. 5 of 5 while `busy`, 5 of 5 while `shell` (turn finished, title static); pure `idle` and `waiting` not tested. If that fails too, only bring Ghostty forward.
3. **Account of a session opened by hand: resolved from cswap's source, not seen live.** `cswap run` sets `CLAUDE_CONFIG_DIR` to the profile folder for a non-active account and runs plain `claude` for the active one. No profile session was running during the check. After `cswap switch`, an older `~/.claude` session may show the wrong account.

Other facts: `initial input` runs in the normal interactive shell, sees the `claude` function and sets `working directory`. A tab created with `command` had an empty `working directory` and stayed open after the command ended. The default `claude agents --json` does not list profile sessions.

## Not doing

Embedded terminal, snoozing, account rotation, Codex, reading tokens.

## Later, not approved yet

Show which folders are mapped to which account (`cswap map`). The owner left it for the next session.

## Approaches considered

- **Swift panel + Ghostty (picked)**: native app, toolchain installed, existing terminal kept.
- PySide6 + Ghostty: simpler to edit for a Python developer, but Qt dependency and more packaging work.
- Electron + xterm.js: one window, but means building a terminal.
- TUI in a Ghostty split: simplest, but visible only in its own tab.
- Rust, C++/Qt: not installed, no benefit here.
