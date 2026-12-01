import Foundation

/// Profile folders of cswap sit in `<home>/.claude-swap-backup/sessions/<num>-<email-slug>`.
/// Only the number may leave this file: the rest of the name is an email.
func profileFolder(slot: Int, home: URL) -> URL? {
    profileFolders(home: home).first { $0.slot == slot }?.url
}

func profileFolders(home: URL) -> [(slot: Int, url: URL)] {
    let root = home.appending(path: ".claude-swap-backup/sessions")
    let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
    return names.compactMap { name in
        guard let match = name.wholeMatch(of: /(\d+)-.*/), let slot = Int(match.1) else { return nil }
        return (slot, root.appending(path: name))
    }
}

public struct SessionStore: Sendable {
    private let home: URL
    private let processes: any ProcessReading

    public init(home: URL, processes: any ProcessReading) {
        self.home = home
        self.processes = processes
    }

    public func load() -> [Session] {
        running().filter { $0.kind == "interactive" }.map(\.session)
    }

    /// Every live session, background ones included.
    public func runningIds() -> Set<String> {
        Set(running().map(\.session.sessionId))
    }

    private func running() -> [(kind: String, session: Session)] {
        var folders: [(ProfileRef, URL)] = [(.defaultProfile, home.appending(path: ".claude"))]
        folders += profileFolders(home: home).map { (.slot($0.slot), $0.url) }
        return folders.flatMap { profile, url in sessions(in: url.appending(path: "sessions"), profile: profile) }
    }

    private func sessions(in folder: URL, profile: ProfileRef) -> [(kind: String, session: Session)] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names
            .filter { $0.wholeMatch(of: /\d+\.json/) != nil }
            .compactMap { session(at: folder.appending(path: $0), profile: profile) }
    }

    // Claude rewrites these files while we read them, so a file that does not parse is skipped until the next poll.
    private func session(at file: URL, profile: ProfileRef) -> (kind: String, session: Session)? {
        guard let data = try? Data(contentsOf: file),
              let record = try? JSONDecoder().decode(Record.self, from: data),
              let facts = processes.facts(pid: record.pid),
              let started = Self.parseStart(record.procStart),
              abs(facts.startedAt.timeIntervalSince(started)) <= 1
        else { return nil }

        let updated = record.statusUpdatedAt ?? record.updatedAt ?? 0
        let session = Session(
            pid: record.pid, sessionId: record.sessionId, cwd: record.cwd, name: record.name,
            nameSource: record.nameSource, status: SessionStatus(raw: record.status),
            statusUpdatedAt: Date(timeIntervalSince1970: updated / 1000), profile: profile
        )
        return (record.kind, session)
    }

    private static func parseStart(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return formatter.date(from: text)
    }

    private struct Record: Decodable {
        let pid: Int32
        let sessionId: String
        let cwd: String
        let name: String?
        let nameSource: String?
        let kind: String
        let status: String?
        let statusUpdatedAt: Double?
        let updatedAt: Double?
        let procStart: String
    }
}
