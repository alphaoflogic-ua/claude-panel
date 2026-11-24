import Foundation
@testable import ClaudePanelCore

final class TempHome {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "claude-panel-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    @discardableResult
    func write(_ text: String, to path: String) throws -> URL {
        let file = url.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        return file
    }
}

struct FakeProcesses: ProcessReading {
    var table: [Int32: ProcessFacts] = [:]
    func facts(pid: Int32) -> ProcessFacts? { table[pid] }
}

func makeSession(
    id: String = "s1", pid: Int32 = 10, cwd: String = "/tmp/x", name: String? = nil, nameSource: String? = nil,
    status: SessionStatus = .busy, updated: Date = Date(timeIntervalSince1970: 0), profile: ProfileRef = .defaultProfile
) -> Session {
    Session(pid: pid, sessionId: id, cwd: cwd, name: name, nameSource: nameSource,
            status: status, statusUpdatedAt: updated, profile: profile)
}
