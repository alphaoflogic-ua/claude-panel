import Foundation
import Testing
@testable import ClaudePanelCore

@Suite struct SessionStoreTests {
    let home: TempHome
    // Tue Nov 24 16:08:05 2026 UTC
    let start = Date(timeIntervalSince1970: 1_795_536_485)

    init() throws { home = try TempHome() }

    func json(pid: Int, kind: String = "interactive", status: String = "busy") -> String {
        """
        {"pid":\(pid),"sessionId":"s\(pid)","cwd":"/tmp/x","name":"x-1","nameSource":"derived","kind":"\(kind)",
        "status":"\(status)","statusUpdatedAt":1795536500000,"updatedAt":1795536400000,
        "procStart":"Tue Nov 24 16:08:05 2026"}
        """
    }

    func store(alive: [Int32], startedAt: Date? = nil) -> SessionStore {
        let facts = ProcessFacts(startedAt: startedAt ?? start, tty: "/dev/ttys001")
        return SessionStore(home: home.url, processes: FakeProcesses(table: Dictionary(uniqueKeysWithValues: alive.map { ($0, facts) })))
    }

    @Test func readsDefaultAndProfileFolders() throws {
        try home.write(json(pid: 10), to: ".claude/sessions/10.json")
        try home.write(json(pid: 11), to: ".claude-swap-backup/sessions/2-user_example.com/sessions/11.json")
        let sessions = store(alive: [10, 11]).load().sorted { $0.pid < $1.pid }
        #expect(sessions.map(\.profile) == [.defaultProfile, .slot(2)])
        #expect(sessions.first?.statusUpdatedAt == Date(timeIntervalSince1970: 1_795_536_500))
    }

    @Test func skipsMalformedFile() throws {
        try home.write(json(pid: 10), to: ".claude/sessions/10.json")
        try home.write(#"{"pid":"#, to: ".claude/sessions/12.json")
        #expect(store(alive: [10, 12]).load().map(\.pid) == [10])
    }

    @Test func skipsReusedPid() throws {
        try home.write(json(pid: 10), to: ".claude/sessions/10.json")
        #expect(store(alive: [10], startedAt: start.addingTimeInterval(3600)).load().isEmpty)
        #expect(store(alive: [10]).load().count == 1)
    }

    @Test func skipsDeadPid() throws {
        try home.write(json(pid: 10), to: ".claude/sessions/10.json")
        #expect(store(alive: []).load().isEmpty)
    }

    @Test func skipsNonInteractiveKind() throws {
        try home.write(json(pid: 10, kind: "bg"), to: ".claude/sessions/10.json")
        #expect(store(alive: [10]).load().isEmpty)
    }

    @Test func opensOnlyPidJson() throws {
        try home.write(json(pid: 10), to: ".claude/sessions/10.json")
        let key = try home.write("secret", to: ".claude/sessions/10.key")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: key.path)
        try home.write(json(pid: 13), to: ".claude/sessions/notes.json")
        #expect(store(alive: [10, 13]).load().map(\.pid) == [10])
    }

    @Test func unknownStatusIsKept() throws {
        try home.write(json(pid: 10, status: "new"), to: ".claude/sessions/10.json")
        #expect(store(alive: [10]).load().map(\.status) == [.unknown])
    }

    @Test func parsesPaddedSingleDigitDay() throws {
        let text = json(pid: 10).replacingOccurrences(of: "Tue Nov 24", with: "Wed Nov  4")
        try home.write(text, to: ".claude/sessions/10.json")
        #expect(store(alive: [10], startedAt: start.addingTimeInterval(-20 * 86400)).load().count == 1)
    }

    @Test func sections() {
        #expect([SessionStatus.waiting, .idle].map(section(for:)) == [.waitingForYou, .waitingForYou])
        #expect([SessionStatus.busy, .shell, .unknown].map(section(for:)) == [.working, .working, .working])
    }

    @Test func sortsWaitingBeforeIdleThenNewestFirst() {
        let at = { (s: Double) in Date(timeIntervalSince1970: s) }
        let list = [
            makeSession(id: "idleNew", status: .idle, updated: at(9)),
            makeSession(id: "waitOld", status: .waiting, updated: at(1)),
            makeSession(id: "idleOld", status: .idle, updated: at(2)),
            makeSession(id: "waitNew", status: .waiting, updated: at(5)),
        ]
        #expect(sorted(list).map(\.id) == ["waitNew", "waitOld", "idleNew", "idleOld"])
    }

    @Test func systemReaderSeesThisProcess() {
        let facts = SystemProcessReader().facts(pid: getpid())
        #expect(facts != nil)
        #expect((facts?.startedAt ?? .distantPast) <= Date())
        #expect(SystemProcessReader().facts(pid: 99_999_999) == nil)
    }
}
