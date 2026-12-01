# claude-panel

Small native macOS panel that lists running Claude Code sessions and opens new ones in its built-in terminal (SwiftTerm). Personal tool, macOS only.

- Design (approved 2026-11-24): `docs/superpowers/specs/2026-11-24-claude-panel-design.md`. Read it first.
- State: one window (SwiftTerm on the right, folders by account on the left) built; the owner is trying it out. The plan describes the earlier two-window version. Build: `scripts/bundle.sh`. Tests: `swift test`.
- Toolchain: Xcode 27.2, Swift 6.4.2, macOS 27.2, arm64. Ghostty 1.3.1 (only its config and themes are used), Claude Code 2.1.323, cswap 1.2.0.

## Documentation

Look up Swift and Apple APIs in context7 before using them:

- SwiftUI: `/websites/developer_apple_swiftui`
- Swift: `/swiftlang/swift`
- Concurrency migration: `/swiftlang/swift-migration-guide`

Their coverage of Swift 6.4 / Xcode 27 is not confirmed. If an API looks missing or outdated, check the installed SDK instead of guessing.

## Boundaries

- Never read, store or log Claude tokens or Keychain entries. Sessions start only by typing the owner's `claude` in a shell; the panel never selects an account. Never run `claude` with a cswap profile's `CLAUDE_CONFIG_DIR`.
- Account emails and organization names may appear only in the settings window where accounts are renamed, never in the main window. Never commit them.
