# claude-panel Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A narrow macOS window that lists running Claude Code sessions, jumps to their Ghostty tabs and opens new ones from folder bookmarks.

**Architecture:** A SwiftPM package. `ClaudePanelCore` holds everything testable (session files, transcripts, accounts, settings, Ghostty control). `ClaudePanel` is a thin SwiftUI executable. A script wraps the binary into an `.app`.

**Tech Stack:** Swift 6.4, SwiftUI, Swift Testing, `/usr/bin/osascript`. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-11-24-claude-panel-design.md`

## Global Constraints

- macOS only, arm64. `swift-tools-version: 6.0`, `platforms: [.macOS(.v15)]` (`windowLevel(_:)` needs 15).
- Look up Swift and Apple APIs in context7 before using them; check the installed SDK if one looks missing.
- Never read `.key` files, `.credentials.json`, `.claude.json`, Keychain entries or process environments.
- Never run `claude` with a cswap profile's `CLAUDE_CONFIG_DIR`. Sessions start only by typing `claude` in a shell.
- Emails and organization names appear only in the settings window. Never write them to disk, logs or fixtures. Fixtures use `user@example.com`.
- Profile folder names contain an email: keep only the leading number.
- UI copy and code in English. No AI attribution in commits.
- Subprocesses get absolute paths and an argument array, never a shell string.
- Commit directly to `main` (owner's decision, 2026-11-24).

## Review Focus

- Session file half-written or malformed: skip that session this tick, keep the others (Task 1).
- Pid reused by another process: no ghost card (Task 1).
- Account slots reordered with `cswap swap`: a display name follows the account, not the slot (Task 3).
- Folder with quotes or spaces: the tab opens there and nothing else is executed (Task 4).
- Ghostty not running or Automation denied: the panel shows an error line and keeps polling (Tasks 4, 6).

## Files

```
Package.swift
Sources/ClaudePanelCore/{Session,SessionStore,ProcessInfoReader,Transcript,Accounts,PanelConfig,Ghostty,TabLocator}.swift
Sources/ClaudePanel/{ClaudePanelApp,PanelModel,PanelView,SettingsView}.swift
Tests/ClaudePanelCoreTests/*.swift
Support/Info.plist
scripts/bundle.sh
```

---

### Task 1: Session list

**Files:** Create `Package.swift`, `Session.swift`, `SessionStore.swift`, `ProcessInfoReader.swift`; test `SessionStoreTests.swift`.

**Interfaces — produces:**

```swift
public enum SessionStatus: Sendable, Equatable { case busy, shell, idle, waiting, unknown }
public enum ProfileRef: Sendable, Hashable { case defaultProfile, slot(Int) }
public struct Session: Sendable, Identifiable, Equatable {   // id == sessionId
    public let pid: Int32, sessionId: String, cwd: String, name: String?, nameSource: String?
    public let status: SessionStatus, statusUpdatedAt: Date, profile: ProfileRef
}
public enum SessionSection: Sendable { case waitingForYou, working }
public struct ProcessFacts: Sendable { public let startedAt: Date; public let tty: String? }  // tty "/dev/ttys001"
public protocol ProcessReading: Sendable { func facts(pid: Int32) -> ProcessFacts? }
public struct SessionStore: Sendable {
    public init(home: URL, processes: any ProcessReading)
    public func load() -> [Session]
}
public func section(for: SessionStatus) -> SessionSection
public func sorted(_: [Session]) -> [Session]
```

- [ ] **Step 1: Write failing tests** against a temporary home directory:
  - `readsDefaultAndProfileFolders`: `.claude/sessions/10.json` gives `.defaultProfile`; `.claude-swap-backup/sessions/2-user_example.com/sessions/11.json` gives `.slot(2)`.
  - `skipsMalformedFile`: `{"pid":` next to a valid file; `load().map(\.pid) == [10]`.
  - `skipsReusedPid`: `procStart` `"Tue Nov 24 16:08:05 2026"` (UTC) with `startedAt` one hour later; `load().isEmpty`. Same second: present.
  - `skipsDeadPid`, `skipsNonInteractiveKind` (`kind: "bg"`).
  - `opensOnlyPidJson`: an unreadable (mode 000) `10.key` and `notes.json` beside it do not change the result.
  - `sections`: waiting and idle give `.waitingForYou`; busy, shell, unknown give `.working`. A status string `"new"` decodes to `.unknown`.
  - `sortsWaitingBeforeIdleThenNewestFirst`.
- [ ] **Step 2:** Run `swift test`. Expected: FAIL, types not defined.
- [ ] **Step 3: Implement.** Match names with `^\d+\.json$`. Parse `procStart` with `en_US_POSIX`, UTC, `EEE MMM d HH:mm:ss yyyy`, 1 s tolerance. `statusUpdatedAt` is epoch milliseconds, fall back to `updatedAt`. `SystemProcessReader: ProcessReading` uses `sysctl` `KERN_PROC_PID` (`p_starttime`, `e_tdev` through `devname`).
- [ ] **Step 4:** Run `swift test`. Expected: PASS.
- [ ] **Step 5:** `git commit -m "feat: read running sessions"`

### Task 2: Transcript title and last phrase

**Files:** Create `Transcript.swift`; test `TranscriptTests.swift`.

**Interfaces — produces:**

```swift
public struct TranscriptInfo: Sendable, Equatable { public let title: String?; public let lastPhrase: String? }
public actor TranscriptReader {
    public init(home: URL)
    public func info(sessionId: String, profile: ProfileRef) -> TranscriptInfo
}
public func displayName(session: Session, info: TranscriptInfo) -> String
```

- [ ] **Step 1: Write failing tests:**
  - `lastPhraseIsLastMainChainText`: ignores `isSidechain: true`, `thinking` and `tool_use` blocks.
  - `customTitleWinsOverAiTitle`: records `custom-title`/`customTitle` and `ai-title`/`aiTitle`; the last of each type counts.
  - `findsPhraseBeyondFirstChunk`: 300 KB of `tool_use` lines after the text.
  - `ignoresPartialLastLine`; `missingFileGivesNils`.
  - `unchangedFileIsNotReread`: same size and mtime returns the cached value.
  - `displayName`: `nameSource == "user"` gives `name`; otherwise title, then `name`, then `"Session"`.
- [ ] **Step 2:** Run `swift test --filter TranscriptTests`. Expected: FAIL.
- [ ] **Step 3: Implement.** Find `projects/*/<sessionId>.jsonl` in `~/.claude`, then in the slot's profile; cache the path. Read from the end, 256 KB doubling to 4 MB, until both values are found. Collapse whitespace in the phrase, cut to 160 characters.
- [ ] **Step 4:** Run the filter again. Expected: PASS.
- [ ] **Step 5:** `git commit -m "feat: read session title and last phrase"`

### Task 3: Accounts and local config

**Files:** Create `Accounts.swift`, `PanelConfig.swift`; test `AccountsTests.swift`, `PanelConfigTests.swift`.

**Interfaces — produces:**

```swift
public struct AccountRef: Sendable, Equatable { public let number: Int, active: Bool, identity: String }
public struct AccountDetails: Sendable { public let ref: AccountRef, email: String, organizationName: String? } // settings window only
public protocol AccountSource: Sendable { func refs() async throws -> [AccountRef]; func details() async throws -> [AccountDetails] }
public struct CswapAccounts: AccountSource { public init(home: URL) }   // <home>/.local/bin/cswap list --json
public struct Bookmark: Codable, Sendable, Identifiable, Equatable { public var id: UUID, name: String, path: String }
public struct PanelConfig: Codable, Sendable, Equatable {
    public var bookmarks: [Bookmark], accountNames: [String: String]   // key: identity
    public var alwaysOnTop: Bool, showMode: Bool
}
public struct ConfigStore: Sendable { public init(file: URL); public func load() throws -> PanelConfig; public func save(_: PanelConfig) throws }
public func accountName(profile: ProfileRef, refs: [AccountRef], config: PanelConfig) -> String
public func folderLabel(cwd: String, config: PanelConfig) -> String
```

- [ ] **Step 1: Write failing tests:**
  - `identityIsHashNotEmail`: `identity` is the 64-character hex SHA-256 of `email + "|" + (organizationUuid ?? "")` and does not contain `"user@example.com"`.
  - `nameFollowsAccountAfterSlotSwap`: swap `number` of two refs, the name moves with `identity`.
  - `unnamedIsNeutral`: slot 2 gives `"Account 2"`; default profile with active number 1 gives `"Account 1"`; no refs at all gives `"Account"`.
  - `configRoundTrips`; `missingFileGivesDefaults` (all empty/false); `corruptFileThrowsAndIsNotOverwritten`.
  - `savedConfigHasNoEmail`.
  - `showModeFolder`: bookmark name on exact path match, else `"Folder"`. `normalFolder`: `~/projects/x`.
- [ ] **Step 2:** Run `swift test`. Expected: FAIL.
- [ ] **Step 3: Implement.** Config lives at `~/Library/Application Support/claude-panel/config.json`, atomic write. Decode only `accounts[].number, email, organizationName, organizationUuid, active`.
- [ ] **Step 4:** Run `swift test`. Expected: PASS.
- [ ] **Step 5:** `git commit -m "feat: account display names and local config"`

### Task 4: Ghostty control

**Files:** Create `Ghostty.swift`; test `GhosttyTests.swift`.

**Interfaces — produces:**

```swift
public struct GhosttyTerminal: Sendable, Equatable { public let id: String, title: String }
public enum GhosttyError: Error, Equatable { case notRunning, notPermitted, failed(String) }
public protocol GhosttyControlling: Sendable {
    func terminals() async throws -> [GhosttyTerminal]
    func focus(id: String) async throws
    func activate() async throws
    func openClaude(in path: String) async throws
}
public protocol CommandRunning: Sendable { func run(_ executable: String, _ args: [String]) async throws -> (status: Int32, out: String, err: String) }
public struct Ghostty: GhosttyControlling { public init(runner: any CommandRunning, isRunning: @escaping @Sendable () -> Bool) }
```

- [ ] **Step 1: Write failing tests** with a fake runner:
  - `pathIsAnArgument`: for `/tmp/a "b" & c`, the path is the last argv element and does not occur in the script text.
  - `parsesTerminals`: fields split by U+001F, records by U+001E; a title containing `|` and a newline survives.
  - `notRunningNeverCallsOsascript` for `terminals` and `focus`.
  - `mapsMinus1743ToNotPermitted`; other failures give `.failed`.
- [ ] **Step 2:** Run `swift test --filter GhosttyTests`. Expected: FAIL.
- [ ] **Step 3: Implement** with `osascript -e <script> -- args` and `on run argv`. `isRunning` checks bundle id `com.mitchellh.ghostty`. `openClaude`: surface configuration with `initial working directory` = argument and `initial input` = `"claude" & linefeed`, `new tab in front window`, or `new window` if there is none, then `activate`.
- [ ] **Step 4:** Run the filter again. Expected: PASS.
- [ ] **Step 5:** `git commit -m "feat: control Ghostty"`

### Task 5: Find the tab of a session

**Files:** Create `TabLocator.swift`; test `TabLocatorTests.swift`.

**Interfaces — consumes** `GhosttyControlling`, `ProcessReading`, `Session`. **Produces:**

```swift
public protocol TitleWriting: Sendable { func write(title: String, tty: String) throws }
public actor TabLocator {
    public init(ghostty: any GhosttyControlling, processes: any ProcessReading, writer: any TitleWriting)
    public func reveal(_ session: Session, title: String?) async throws -> Bool   // false: only activated Ghostty
}
```

- [ ] **Step 1: Write failing tests:**
  - `uniqueTitleFocusesWithoutMarker`: title `"◐ Fix login"` matches `"Fix login"`; the writer is not called.
  - `duplicateTitlesUseMarker` and `missingTitleUsesMarker`: the terminal showing the marker is focused and its previous title is written back.
  - `restoresTitleWhenFocusThrows`.
  - `markerNotFoundActivatesOnly`: returns `false`, after 5 lookups 100 ms apart.
  - `cachedTerminalIsReusedWhileItExists`, keyed by `sessionId`.
  - `noTtyActivatesOnly`; `controlCharactersAreStripped` from any title written.
- [ ] **Step 2:** Run `swift test --filter TabLocatorTests`. Expected: FAIL.
- [ ] **Step 3: Implement.** Strip one leading non-alphanumeric glyph plus a space before comparing. Marker `claude-panel-<8 hex>`. Writer emits `ESC ] 2 ; <title> BEL`, opening the tty with `O_WRONLY | O_NOCTTY | O_NONBLOCK`, only for paths matching `^/dev/ttys\d+$`. If the marker was never seen, the previous title is unknown: write the session title, or an empty one.
- [ ] **Step 4:** Run the filter again. Expected: PASS.
- [ ] **Step 5:** `git commit -m "feat: jump to a session's tab"`

### Task 6: The app

**Files:** Create `ClaudePanelApp.swift`, `PanelModel.swift`, `PanelView.swift`, `SettingsView.swift`, `Support/Info.plist`, `scripts/bundle.sh`.

**Interfaces — consumes** everything above. `PanelModel` is `@MainActor @Observable`; file reading runs off the main actor.

- [ ] **Step 1: Panel.** `Window("Claude", id: "panel")`, width 260–360, `.windowLevel(config.alwaysOnTop ? .floating : .normal)`. Sections "Waiting for you", "Working", "New session". Card: name, folder, account name, status, last phrase (2 lines). `waiting` is highlighted. Poll every 2 s; account refs at start, every 5 minutes and after settings close. Toggles: "Always on top", "Show mode". "+ Folder" uses `fileImporter` for folders; a bookmark's context menu has Rename and Remove.
- [ ] **Step 2: Show mode.** Hides session name ("Session"), path (`folderLabel`) and last phrase.
- [ ] **Step 3: Errors.** One line under the header: "Ghostty is not running", "Allow Claude Panel to control Ghostty in System Settings > Privacy & Security > Automation", or the message. Polling goes on. With a corrupt config, show the error and disable saving.
- [ ] **Step 4: Settings.** `Settings` scene: one row per account with email, organization and a name field. Details are loaded on open and dropped on close; `PanelModel` never holds them.
- [ ] **Step 5: Bundle.** `Info.plist`: `CFBundleIdentifier` `local.claude-panel`, `NSAppleEventsUsageDescription` "Opens and focuses Claude Code tabs in Ghostty." `bundle.sh`: `swift build -c release`, assemble `build/Claude Panel.app`, `codesign --force --sign -`. Ad hoc signing can make macOS ask for Automation again after a rebuild.
- [ ] **Step 6:** Run `swift test && scripts/bundle.sh`. Expected: PASS, the `.app` exists.
- [ ] **Step 7: Check live with the owner** (opens tabs in their Ghostty, so ask first):
  - two sessions in one folder: each card opens its own tab;
  - a bookmark opens a tab with `claude` and the owner's account mapping;
  - a session in a mapped folder shows the right account (risk 3, not seen live yet);
  - answering a permission prompt moves the card to "Working" within about 2 s;
  - show mode and the main window show no email, organization or path;
  - quitting the panel leaves sessions running.
- [ ] **Step 8:** Update "State" in `CLAUDE.md`. `git commit -m "feat: panel window, settings and app bundle"`

## Builder's calls to confirm

- Only `interactive` sessions are shown: background ones have no tab.
- A card shows the owner's session name if set, otherwise Claude's generated title instead of names like `claude-panel-7f`.
- `cswap list` runs every 5 minutes; whether it goes online for usage data was not checked.
- The panel stores a hash of the account identity, not the email, as the key for display names.
