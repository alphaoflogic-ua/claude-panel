# One window: terminal plus session panel

Why: the owner wants one window, the terminal filling it and the panel on the left, instead of a separate panel next to Ghostty. Researched on 2026-11-24 by three agents. Nothing here was run or built. Sources are marked [read] (opened, partly through a page summarizer) or [snippet].

macOS gives no way to put another app's window inside ours (not researched, general platform knowledge), so the terminal has to run in our process, or the two windows have to be kept side by side.

## Options

| | SwiftTerm | libghostty (full) | Existing app | Docked panel |
|---|---|---|---|---|
| One window | yes | yes | yes | no, looks like one |
| Is it Ghostty | no | yes | yes, the engine | yes |
| Getting it | Swift package | build with Zig ourselves | install | Accessibility API |
| API status | MIT, 1.99.x; 2.0 unreleased | internal, undocumented, no stability promise | n/a | public |
| Bookmarks, account names | ours | ours | not found in any | ours |

### SwiftTerm

- v1.99.3 on 2026-11-06, MIT, very active, mainly one maintainer. [read]
- `LocalProcessTerminalView.startProcess(executable:args:environment:execName:currentDirectory:)`, `process.shellPid`, callbacks for title and OSC 7 folder. Login shell via `execName: "-zsh"` is an inference. [read]
- CoreGraphics by default, Metal optional. Synchronized output, kitty keyboard, OSC 8, OSC 52 are implemented. Ligatures: not found. Shift+Enter in Claude Code: not verified. [read]
- TUI performance issues #738 and #658 are closed. Open: #833 (a fallback glyph drawn small), #826 and #835 (IME), #583 (no alt-screen scrollback). [read]
- Source: https://github.com/migueldeicaza/SwiftTerm

### libghostty

- `include/ghostty.h` calls itself an internal embedder API, not designed for external use. `libghostty-vt` is stable but has no rendering and no PTY. [read]
- No official GhosttyKit build. Ghostty 1.3.1 needs Zig 0.15.2 (not installed here). Building with Xcode 27.2: not verified. [read]
- The surface config takes a working directory, environment and initial input; foreground pid and tty are available; the default config files can be loaded. [read]
- The host must supply clipboard, keyboard, IME and tab handling. cmux and Zentty do it from pinned builds. MIT. [read]
- Sources: https://github.com/ghostty-org/ghostty, https://github.com/dedene/zentty/blob/main/docs/ghosttykit-setup.md, https://mitchellh.com/writing/libghostty-is-coming

### Existing apps

- agterm: MIT, libghostty, v0.44.1 on 2026-11-22, login shell, session sidebar with status from hooks, CLI. https://github.com/umputun/agterm [read]
- Rook: fork of agterm, can use the global Ghostty config, no releases. https://github.com/jokius/rook [read]
- cmux: GPL-3.0-or-later, reads the Ghostty config, only a nightly pre-release found. https://github.com/manaflow-ai/cmux [read]
- tkzmux: MIT, libghostty-vt with its own renderer. https://github.com/tkz0/tkzmux [read]
- Not found in any: one-click folder bookmarks, account display names.

## Recommendation

SwiftTerm, starting with a small prototype: one window, one zsh, the owner's `claude` in it. Check Claude Code rendering, Shift+Enter, Cyrillic, paste and speed, with Metal on and off. If it is not good enough, build libghostty behind the same interface.

Either embedded option keeps `SessionStore`, `TranscriptReader`, accounts, config and show mode. `Ghostty.swift` and the title marker go away: our own terminal knows its tty. Quitting the app would end the sessions inside it, unlike now.
