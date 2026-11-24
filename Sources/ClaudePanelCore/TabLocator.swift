import Darwin
import Foundation

public protocol TitleWriting: Sendable {
    func write(title: String, tty: String) throws
}

func titleSequence(_ title: String) -> String {
    let clean = String(String.UnicodeScalarView(title.unicodeScalars.filter { $0.properties.generalCategory != .control }))
    return "\u{1B}]2;\(clean)\u{07}"
}

public struct TTYTitleWriter: TitleWriting {
    public init() {}

    public func write(title: String, tty: String) throws {
        guard tty.wholeMatch(of: /\/dev\/ttys\d+/) != nil else { throw POSIXError(.ENOTTY) }
        let descriptor = open(tty, O_WRONLY | O_NOCTTY | O_NONBLOCK)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        let bytes = Array(titleSequence(title).utf8)
        guard Darwin.write(descriptor, bytes, bytes.count) == bytes.count else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}

/// Ghostty exposes neither tty nor pid, so a tab is found by its title, or by a title marker written to the tty.
public actor TabLocator {
    private static let attempts = 5

    private let ghostty: any GhosttyControlling
    private let processes: any ProcessReading
    private let writer: any TitleWriting
    private let pause: Duration
    private var known: [String: String] = [:]
    private var searches: [String: Task<Bool, any Error>] = [:]

    public init(
        ghostty: any GhosttyControlling, processes: any ProcessReading, writer: any TitleWriting,
        pause: Duration = .milliseconds(100)
    ) {
        self.ghostty = ghostty
        self.processes = processes
        self.writer = writer
        self.pause = pause
    }

    /// Returns false when only Ghostty itself could be brought forward.
    public func reveal(_ session: Session, title: String?) async throws -> Bool {
        // A second click joins the search: two markers on one tty would hide each other.
        if let running = searches[session.sessionId] { return try await running.value }
        let search = Task { try await find(session, title: title) }
        searches[session.sessionId] = search
        defer { searches[session.sessionId] = nil }
        return try await search.value
    }

    private func find(_ session: Session, title: String?) async throws -> Bool {
        let before = try await ghostty.terminals()

        if let id = known[session.sessionId], before.contains(where: { $0.id == id }) {
            try await ghostty.focus(id: id)
            return true
        }
        if let title {
            let matches = before.filter { stripGlyph($0.title) == title }
            if matches.count == 1 {
                try await ghostty.focus(id: matches[0].id)
                return true
            }
        }
        if let tty = processes.facts(pid: session.pid)?.tty,
           let id = try await findByMarker(tty: tty, before: before, title: title) {
            known[session.sessionId] = id
            try await ghostty.focus(id: id)
            return true
        }
        try await ghostty.activate()
        return false
    }

    private func findByMarker(tty: String, before: [GhosttyTerminal], title: String?) async throws -> String? {
        let marker = "claude-panel-" + String(format: "%08x", UInt32.random(in: .min ... .max))
        try writer.write(title: marker, tty: tty)
        var restored = title ?? ""
        defer { try? writer.write(title: restored, tty: tty) }

        for _ in 0..<Self.attempts {
            try await Task.sleep(for: pause)
            if let id = try await ghostty.terminals().first(where: { $0.title == marker })?.id {
                restored = before.first { $0.id == id }?.title ?? restored
                return id
            }
        }
        return nil
    }

    private func stripGlyph(_ title: String) -> String {
        guard let first = title.first, !first.isLetter, !first.isNumber, title.dropFirst().first == " " else { return title }
        return String(title.dropFirst(2))
    }
}
