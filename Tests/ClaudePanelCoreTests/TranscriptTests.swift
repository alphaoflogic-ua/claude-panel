import Foundation
import Testing
@testable import ClaudePanelCore

@Suite struct TranscriptTests {
    let home: TempHome
    let path = ".claude/projects/-tmp-x/s1.jsonl"

    init() throws { home = try TempHome() }

    func text(_ value: String, sidechain: Bool = false) -> String {
        #"{"type":"assistant","isSidechain":\#(sidechain),"message":{"content":[{"type":"text","text":"\#(value)"}]}}"#
    }
    func block(_ type: String, padding: Int = 0) -> String {
        #"{"type":"assistant","isSidechain":false,"message":{"content":[{"type":"\#(type)","x":"\#(String(repeating: "a", count: padding))"}]}}"#
    }
    func ai(_ t: String) -> String { #"{"type":"ai-title","aiTitle":"\#(t)"}"# }
    func custom(_ t: String) -> String { #"{"type":"custom-title","customTitle":"\#(t)"}"# }

    func info(_ lines: [String], tail: String = "\n") async throws -> TranscriptInfo {
        try home.write(lines.joined(separator: "\n") + tail, to: path)
        return await TranscriptReader(home: home.url).info(sessionId: "s1", profile: .defaultProfile)
    }

    @Test func lastPhraseIsLastMainChainText() async throws {
        let result = try await info([text("first"), text("second\\n  line"), text("side", sidechain: true), block("thinking"), block("tool_use")])
        #expect(result.lastPhrase == "second line")
    }

    @Test func customTitleWinsOverAiTitle() async throws {
        #expect(try await info([ai("A1"), custom("C1"), custom("C2"), ai("A2")]).title == "C2")
        #expect(try await info([ai("A1"), ai("A2 longer")]).title == "A2 longer")
    }

    @Test func findsPhraseBeyondFirstChunk() async throws {
        let filler = (0..<30).map { _ in block("tool_use", padding: 10_000) }
        let result = try await info([ai("T"), text("early")] + filler)
        #expect(result == TranscriptInfo(title: "T", lastPhrase: "early"))
    }

    @Test func ignoresPartialLastLine() async throws {
        let result = try await info([text("done")], tail: "\n" + #"{"type":"assistant","isSidech"#)
        #expect(result.lastPhrase == "done")
    }

    @Test func missingFileGivesNils() async {
        let result = await TranscriptReader(home: home.url).info(sessionId: "none", profile: .slot(2))
        #expect(result == TranscriptInfo(title: nil, lastPhrase: nil))
    }

    @Test func longPhraseIsCut() async throws {
        let result = try await info([text(String(repeating: "я", count: 500))])
        #expect(result.lastPhrase?.count == 160)
    }

    @Test func readsProfileProjects() async throws {
        try home.write(text("from profile") + "\n", to: ".claude-swap-backup/sessions/2-user_example.com/projects/-tmp-x/s1.jsonl")
        let result = await TranscriptReader(home: home.url).info(sessionId: "s1", profile: .slot(2))
        #expect(result.lastPhrase == "from profile")
    }

    @Test func unchangedFileIsNotReread() async throws {
        let file = try home.write(text("one") + "\n", to: path)
        let stamp = Date(timeIntervalSince1970: 1000)
        try FileManager.default.setAttributes([.modificationDate: stamp], ofItemAtPath: file.path)
        let reader = TranscriptReader(home: home.url)
        #expect(await reader.info(sessionId: "s1", profile: .defaultProfile).lastPhrase == "one")

        try home.write(text("two") + "\n", to: path)
        try FileManager.default.setAttributes([.modificationDate: stamp], ofItemAtPath: file.path)
        #expect(await reader.info(sessionId: "s1", profile: .defaultProfile).lastPhrase == "one")

        try FileManager.default.setAttributes([.modificationDate: stamp.addingTimeInterval(5)], ofItemAtPath: file.path)
        #expect(await reader.info(sessionId: "s1", profile: .defaultProfile).lastPhrase == "two")
    }

    @Test func displayNames() {
        let titled = TranscriptInfo(title: "Fix login", lastPhrase: nil)
        let empty = TranscriptInfo(title: nil, lastPhrase: nil)
        #expect(displayName(session: makeSession(name: "mine", nameSource: "user"), info: titled) == "mine")
        #expect(displayName(session: makeSession(name: "x-7f", nameSource: "derived"), info: titled) == "Fix login")
        #expect(displayName(session: makeSession(cwd: "/w/my-app", name: "my-app-7f", nameSource: "derived"), info: empty) == "my-app")
        #expect(displayName(session: makeSession(name: "x-7f"), info: empty) == "x-7f")
        #expect(displayName(session: makeSession(), info: empty) == "Session")
    }
}
