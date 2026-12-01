import Foundation
import Testing
@testable import ClaudePanelCore

@Suite struct HistoryTests {
    let home: TempHome
    let one = "11111111-1111-4111-8111-111111111111"
    let two = "22222222-2222-4222-8222-222222222222"

    init() throws { home = try TempHome() }

    /// The folder name Claude gives to a project: everything but ASCII letters and digits becomes a dash.
    func encoded(_ path: String) -> String {
        path.replacing(/[^A-Za-z0-9]/, with: "-")
    }
    func folder(_ path: String) throws -> String {
        let url = home.url.resolvingSymlinksInPath().appending(path: path)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }
    func user(_ text: String, cwd: String, meta: Bool = false) -> String {
        #"{"type":"user","isMeta":\#(meta),"cwd":"\#(cwd)","message":{"content":"\#(text)"}}"#
    }
    let answer = #"{"type":"assistant","message":{"content":[{"type":"text","text":"ok"}]}}"#

    @discardableResult
    func save(_ id: String, _ lines: [String], project: String, root: String = ".claude/projects", at time: TimeInterval = 0) throws -> URL {
        let file = try home.write(lines.joined(separator: "\n") + "\n", to: "\(root)/\(project)/\(id).jsonl")
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: time)], ofItemAtPath: file.path)
        return file
    }
    func items(excluding: Set<String> = []) async -> [HistoryItem] {
        await HistoryReader(home: home.url).items(excluding: excluding)
    }

    @Test func newestFirstWithTitleAndFolder() async throws {
        let app = try folder("my.app")
        try save(one, [user("hi", cwd: app), answer, #"{"type":"ai-title","aiTitle":"Old"}"#], project: encoded(app), at: 100)
        try save(two, [user("hi", cwd: app), answer, #"{"type":"custom-title","customTitle":"Mine"}"#, #"{"type":"ai-title","aiTitle":"New"}"#], project: encoded(app), at: 200)
        let list = await items()
        #expect(list.map(\.id) == [two, one])
        #expect(list.map(\.title) == ["Mine", "Old"])
        #expect(list.map(\.folder) == [app, app])
    }

    @Test func untitledDialogIsNamedAfterTheFirstRealPrompt() async throws {
        let app = try folder("app")
        try save(one, [user("caveat", cwd: app, meta: true), user("<command-name>/clear</command-name>", cwd: app), user("Fix\\n  login", cwd: app), answer], project: encoded(app))
        #expect(await items().map(\.title) == ["Fix login"])
    }

    @Test func dialogWithoutAnAnswerIsEmpty() async throws {
        let app = try folder("app")
        try save(one, [user("hello", cwd: app)], project: encoded(app))
        let item = try #require(await items().first)
        #expect(item.title == "Empty")
        #expect(item.canOpen == false)
    }

    @Test func movedFolderIsFoundByTheProjectName() async throws {
        let app = try folder("new place/my-app")
        try save(one, [user("hi", cwd: "/gone/my-app"), answer], project: encoded(app))
        let item = try #require(await items().first)
        #expect(item.folder == app)
        #expect(item.canOpen)
    }

    @Test func missingFolderCannotBeOpenedButKeepsItsPath() async throws {
        let gone = home.url.path + "/gone"
        try save(one, [user("hi", cwd: gone), answer], project: encoded(gone))
        let item = try #require(await items().first)
        #expect(item.folder == nil)
        #expect(item.recordedFolder == gone)
        #expect(item.canOpen == false)
    }

    @Test func skipsRunningDialogsSubagentsAndOtherFiles() async throws {
        let app = try folder("app")
        let project = encoded(app)
        try save(one, [user("hi", cwd: app), answer], project: project)
        try save(two, [user("hi", cwd: app), answer], project: project)
        try save("agent-1", [user("hi", cwd: app), answer], project: "\(project)/\(one)/subagents")
        try save("x; rm -rf ~", [user("hi", cwd: app), answer], project: project)
        try home.write("# memory", to: ".claude/projects/\(project)/memory/MEMORY.md")
        #expect(await items(excluding: [two]).map(\.id) == [one])
    }

    @Test func profileLinkedToTheSharedFolderIsNotListedTwice() async throws {
        let app = try folder("app")
        try save(one, [user("hi", cwd: app), answer], project: encoded(app))
        let profile = home.url.appending(path: ".claude-swap-backup/sessions/2-user_example.com")
        try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: profile.appending(path: "projects"), withDestinationURL: home.url.appending(path: ".claude/projects"))
        #expect(await items().map(\.id) == [one])
    }

    @Test func titleFarFromTheEndOfALongDialogFallsBackToThePrompt() async throws {
        let app = try folder("app")
        let filler = #"{"type":"progress","x":"\#(String(repeating: "a", count: 300_000))"}"#
        try save(one, [user("Start here", cwd: app), answer, filler], project: encoded(app))
        let item = try #require(await items().first)
        #expect(item.title == "Start here")
        #expect(item.canOpen)
    }

    @Test func changedFileIsReread() async throws {
        let app = try folder("app")
        let reader = HistoryReader(home: home.url)
        try save(one, [user("first", cwd: app), answer], project: encoded(app), at: 100)
        #expect(await reader.items(excluding: []).map(\.title) == ["first"])
        try save(one, [user("first", cwd: app), answer, #"{"type":"ai-title","aiTitle":"Named"}"#], project: encoded(app), at: 200)
        #expect(await reader.items(excluding: []).map(\.title) == ["Named"])
    }

    @Test func deletingMovesTheDialogAndItsFolderButNotTheMemory() async throws {
        let app = try folder("app")
        let project = encoded(app)
        let file = try save(one, [user("hi", cwd: app), answer], project: project)
        let other = try save(two, [user("hi", cwd: app), answer], project: project)
        try home.write("x", to: ".claude/projects/\(project)/\(one)/subagents/agent-1.jsonl")
        let memory = try home.write("# memory", to: ".claude/projects/\(project)/memory/MEMORY.md")
        let item = try #require(await items().first { $0.id == one })

        var trashed: [String] = []
        try moveToTrash(item) { url in
            trashed.append(url.lastPathComponent)
            try FileManager.default.removeItem(at: url)
        }
        #expect(trashed == ["\(one).jsonl", one])
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(FileManager.default.fileExists(atPath: other.path))
        #expect(FileManager.default.fileExists(atPath: memory.path))
    }

    @Test func searchMatchesTitleAndFolder() async throws {
        let app = try folder("shop")
        let site = try folder("site")
        try save(one, [user("Fix login", cwd: app), answer], project: encoded(app))
        try save(two, [user("Add page", cwd: site), answer], project: encoded(site))
        let list = await items()
        #expect(matching(list, query: "LOGIN").map(\.id) == [one])
        #expect(matching(list, query: "site").map(\.id) == [two])
        #expect(matching(list, query: "  ").count == 2)
    }
}
