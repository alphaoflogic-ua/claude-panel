import Foundation

public struct GhosttyTerminal: Sendable, Equatable {
    public let id: String
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

public enum GhosttyError: Error, Equatable {
    case notRunning
    case notPermitted
    case failed(String)
}

public protocol GhosttyControlling: Sendable {
    func terminals() async throws -> [GhosttyTerminal]
    func focus(id: String) async throws
    func activate() async throws
    func openClaude(in path: String) async throws
}

public struct Ghostty: GhosttyControlling {
    public static let bundleIdentifier = "com.mitchellh.ghostty"

    private let runner: any CommandRunning
    private let isRunning: @Sendable () -> Bool

    public init(runner: any CommandRunning = SystemCommandRunner(), isRunning: @escaping @Sendable () -> Bool) {
        self.runner = runner
        self.isRunning = isRunning
    }

    public func terminals() async throws -> [GhosttyTerminal] {
        try requireRunning()
        let out = try await script(Self.listScript)
        return out.split(separator: "\u{1E}").compactMap { record in
            let fields = record.split(separator: "\u{1F}", maxSplits: 1, omittingEmptySubsequences: false)
            guard fields.count == 2 else { return nil }
            return GhosttyTerminal(id: String(fields[0]), title: String(fields[1]))
        }
    }

    public func focus(id: String) async throws {
        try requireRunning()
        _ = try await script(Self.focusScript, id)
    }

    public func activate() async throws {
        try requireRunning()
        _ = try await script(Self.activateScript)
    }

    /// Types `claude` into the owner's interactive shell, so their own function picks the account.
    public func openClaude(in path: String) async throws {
        _ = try await script(Self.openScript, path)
    }

    private func requireRunning() throws {
        guard isRunning() else { throw GhosttyError.notRunning }
    }

    private func script(_ source: String, _ args: String...) async throws -> String {
        let result = try await runner.run("/usr/bin/osascript", ["-e", source, "--"] + args)
        guard result.status == 0 else {
            if result.err.contains("(-1743)") { throw GhosttyError.notPermitted }
            throw GhosttyError.failed(result.err.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return result.out
    }

    private static let listScript = """
    tell application id "com.mitchellh.ghostty"
      set out to ""
      repeat with w in windows
        repeat with t in tabs of w
          repeat with x in terminals of t
            set out to out & (id of x) & (character id 31) & (name of x) & (character id 30)
          end repeat
        end repeat
      end repeat
      return out
    end tell
    """

    private static let focusScript = """
    on run argv
      tell application id "com.mitchellh.ghostty"
        focus (first terminal whose id is (item 1 of argv))
        activate
      end tell
    end run
    """

    private static let activateScript = """
    tell application id "com.mitchellh.ghostty" to activate
    """

    private static let openScript = """
    on run argv
      tell application id "com.mitchellh.ghostty"
        set c to new surface configuration
        set initial working directory of c to (item 1 of argv)
        set initial input of c to "claude" & linefeed
        if (count of windows) is 0 then
          new window with configuration c
        else
          new tab in front window with configuration c
        end if
        activate
      end tell
    end run
    """
}
