import Foundation
import os
import Testing
@testable import ClaudePanelCore

final class FakeAccounts: AccountSource, Sendable {
    let fails = OSAllocatedUnfairLock(initialState: false)
    func refs() async throws -> [AccountRef] { try await details().map(\.ref) }
    func mappings() async throws -> [FolderMapping] { [FolderMapping(path: "/tmp/acme", number: 2)] }
    func details() async throws -> [AccountDetails] {
        if fails.withLock({ $0 }) { throw AccountsError.listFailed }
        return [AccountDetails(ref: AccountRef(number: 1, active: true, identity: "aaa"), email: "user@example.com", organizationName: nil)]
    }
}

@MainActor final class FakeHost: TerminalHosting {
    var opened: [String] = []
    var resumed: [String] = []
    var shownFolders: [String] = []
    var shownTTYs: [String] = []
    var folders: Set<String> = []
    var ttys: Set<String> = []
    var selectedTTY: String?

    func open(path: String) { opened.append(path) }
    func resume(sessionId: String, path: String) { resumed.append("\(sessionId) \(path)") }
    func showTerminal(inFolder path: String) -> Bool {
        guard folders.contains(path) else { return false }
        shownFolders.append(path)
        return true
    }
    func showTerminal(tty: String) -> Bool {
        guard ttys.contains(tty) else { return false }
        shownTTYs.append(tty)
        return true
    }
}

@MainActor @Suite struct PanelModelTests {
    let host = FakeHost()
    let home: TempHome
    let accounts = FakeAccounts()

    init() throws {
        home = try TempHome()
        try home.write("""
        {"pid":10,"sessionId":"s1","cwd":"/tmp/acme","name":"acme","nameSource":"user","kind":"interactive",
        "status":"busy","statusUpdatedAt":1,"procStart":"Tue Nov 24 16:08:05 2026"}
        """, to: ".claude/sessions/10.json")
    }

    func model() -> PanelModel {
        let facts = ProcessFacts(startedAt: Date(timeIntervalSince1970: 1_795_536_485), tty: "/dev/ttys005")
        return PanelModel(
            home: home.url, configFile: home.url.appending(path: "config.json"), accounts: accounts,
            processes: FakeProcesses(table: [10: facts]), host: host,
            trash: { try FileManager.default.removeItem(at: $0) }
        )
    }

    @Test func cardOfTheSelectedTabIsActive() async {
        let model = model()
        await model.poll()
        let card = model.working[0]
        #expect(model.isActive(card) == false)
        host.selectedTTY = "/dev/ttys006"
        #expect(model.isActive(card) == false)
        host.selectedTTY = "/dev/ttys005"
        #expect(model.isActive(card))
    }

    @Test func showModeHidesCardsAtOnce() async {
        let model = model()
        await model.poll()
        #expect(model.working.map(\.name) == ["acme"])
        model.setShowMode(true)
        #expect(model.working.map(\.name) == ["Session"])
        #expect(model.working.map(\.folder) == ["Folder"])
    }

    @Test func showModeHidesUsageAtOnce() async {
        let model = model()
        model.update { $0.bookmarks = [Bookmark(id: UUID(), name: "Home", path: home.url.path)] }
        await model.refreshAccounts()
        #expect(model.groups.map(\.usage) == [.unavailable])
        model.setShowMode(true)
        #expect(model.groups.map(\.usage) == [.hidden])
    }

    @Test func showModeHidesDetailsOfAnErrorAlreadyShown() async throws {
        let model = model()
        model.report(NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "/Users/x/acme"]))
        #expect(model.error == "/Users/x/acme")
        model.setShowMode(true)
        #expect(model.error == "Something went wrong")
    }

    @Test func projectsAreListedWithoutCswap() async throws {
        try home.write("", to: "projects/shop/file")
        accounts.fails.withLock { $0 = true }
        let model = model()
        await model.refreshAccounts()
        #expect(model.groups.flatMap(\.folders).map(\.bookmark.name) == ["shop"])
    }

    @Test func showModeHidesTheNameOfAMissingFolder() {
        let model = model()
        model.open(Bookmark(id: UUID(), name: "Acme", path: "/nowhere/acme"))
        #expect(model.error?.contains("Acme") == true)
        model.setShowMode(true)
        #expect(model.error == "This folder no longer exists")
    }

    @Test func showModeWorksWithDamagedSettings() async throws {
        try home.write("{", to: "config.json")
        let model = model()
        await model.poll()
        model.setShowMode(true)
        #expect(model.working.map(\.name) == ["Session"])
    }

    @Test func accountsErrorClearsOnSuccess() async {
        let model = model()
        accounts.fails.withLock { $0 = true }
        #expect(await model.refreshAccounts() == false)
        #expect(model.error == "Could not read accounts from cswap")
        accounts.fails.withLock { $0 = false }
        #expect(await model.refreshAccounts())
        #expect(model.error == nil)
    }

    @Test func accountNameAppearsAtOnce() async {
        let model = model()
        await model.poll()
        await model.refreshAccounts()
        #expect(model.working.map(\.account) == ["Account 1"])
        model.update { $0.accountNames["aaa"] = "Home" }
        #expect(model.working.map(\.account) == ["Home"])
    }

    @Test func doubleClickOnBookmarkOpensOneTab() async throws {
        let model = model()
        let bookmark = Bookmark(id: UUID(), name: "Home", path: home.url.path)
        model.open(bookmark)
        model.open(bookmark)
        #expect(host.opened == [home.url.path])
    }

    @Test func bookmarkShowsTheAccountOfItsFolder() async {
        let model = model()
        await model.refreshAccounts()
        #expect(model.accountName(for: Bookmark(id: UUID(), name: "Acme", path: "/tmp/acme")) == "Account 2")
        #expect(model.accountName(for: Bookmark(id: UUID(), name: "Other", path: "/tmp/other")) == "Account 1")
    }

    @Test func folderWithASessionOutsideTheWindowReportsItInsteadOfOpening() async throws {
        let model = model()
        let path = home.url.path
        try home.write("""
        {"pid":10,"sessionId":"s1","cwd":"\(path)","kind":"interactive","status":"idle","procStart":"Tue Nov 24 16:08:05 2026"}
        """, to: ".claude/sessions/10.json")
        model.update { $0.bookmarks = [Bookmark(id: UUID(), name: "Home", path: path)] }
        await model.poll()
        let folder = try #require(model.groups.first?.folders.first)
        model.select(folder)
        #expect(host.opened.isEmpty)
        #expect(model.error == "This session runs outside the panel")
        host.folders = [path]
        model.select(folder)
        #expect(model.error == nil)
    }

    @Test func sessionIsShownOnlyInsideTheWindow() async {
        let model = model()
        await model.poll()
        model.reveal(model.working[0])
        #expect(host.shownTTYs.isEmpty)
        #expect(model.error == "This session runs outside the panel")
        host.ttys = ["/dev/ttys005"]
        model.reveal(model.working[0])
        #expect(host.shownTTYs == ["/dev/ttys005"])
        #expect(model.error == nil)
    }

    @Test func folderWithAnOpenTerminalIsShownBeforeClaudeRegisters() async throws {
        host.folders = [home.url.path]
        let model = model()
        model.update { $0.bookmarks = [Bookmark(id: UUID(), name: "Home", path: home.url.path)] }
        await model.poll()
        model.select(try #require(model.groups.first?.folders.first))
        #expect(host.shownFolders == [home.url.path])
        #expect(host.opened.isEmpty)
    }

    @Test func projectsAppearWithoutAddingThem() async throws {
        try FileManager.default.createDirectory(at: home.url.appending(path: "projects/site/.git"), withIntermediateDirectories: true)
        let model = model()
        await model.refreshAccounts()
        let item = try #require(model.groups.first?.folders.first)
        #expect(item.bookmark.name == "site")
        model.select(item)
        #expect(host.opened == [item.bookmark.path])

        model.rename(item.bookmark, to: "Shop")
        #expect(model.groups.first?.folders.map(\.bookmark.name) == ["Shop"])
        #expect(model.isIndexed(item.bookmark))
        model.remove(item.bookmark)
        #expect(model.groups.first?.folders.map(\.bookmark.name) == ["Shop"])
    }

    @Test func folderAddedByHandCanBeRemoved() async {
        let model = model()
        model.addBookmark(home.url)
        await model.refreshAccounts()
        let added = model.config.bookmarks[0]
        #expect(model.isIndexed(added) == false)
        model.remove(added)
        #expect(model.config.bookmarks.isEmpty)
    }

    @Test func addedFolderOpensAtOnce() {
        let model = model()
        model.addBookmark(home.url)
        #expect(host.opened == [home.url.path])
    }

    @Test func missingFolderIsReported() {
        let model = model()
        model.open(Bookmark(id: UUID(), name: "Gone", path: home.url.path + "/gone"))
        #expect(model.error == "Folder \"Gone\" no longer exists")
        #expect(host.opened.isEmpty)
    }

    @Test func damagedConfigIsReportedAndKept() throws {
        let file = try home.write("{broken", to: "config.json")
        let model = model()
        model.update { $0.alwaysOnTop = true }
        #expect(model.error == "Settings file is damaged; changes will not be saved")
        #expect(try String(contentsOf: file, encoding: .utf8) == "{broken")
    }

    let dialog = "11111111-1111-4111-8111-111111111111"

    /// Saves a dialog whose folder is the test home.
    @discardableResult
    func saveDialog() throws -> URL {
        let path = home.url.resolvingSymlinksInPath().path
        return try home.write("""
        {"type":"user","cwd":"\(path)","message":{"content":"Fix login"}}
        {"type":"assistant","message":{"content":[{"type":"text","text":"ok"}]}}

        """, to: ".claude/projects/\(path.replacing(/[^A-Za-z0-9]/, with: "-"))/\(dialog).jsonl")
    }

    func running(_ id: String, kind: String = "interactive") throws {
        try home.write("""
        {"pid":10,"sessionId":"\(id)","cwd":"/tmp/acme","kind":"\(kind)","status":"idle","procStart":"Tue Nov 24 16:08:05 2026"}
        """, to: ".claude/sessions/10.json")
    }

    @Test func closedDialogIsListedAndResumedInItsFolder() async throws {
        try saveDialog()
        let model = model()
        await model.poll()
        let item = try #require(model.history.first)
        model.resume(item)
        model.resume(item)
        #expect(host.resumed == ["\(dialog) \(home.url.resolvingSymlinksInPath().path)"])
        #expect(host.opened.isEmpty)
    }

    @Test func runningDialogIsNotInHistory() async throws {
        try saveDialog()
        let model = model()
        await model.poll()
        #expect(model.history.map(\.id) == [dialog])
        try running(dialog, kind: "bg")
        await model.poll()
        #expect(model.history.isEmpty)
    }

    @Test func deletedDialogDisappearsAtOnce() async throws {
        let file = try saveDialog()
        let model = model()
        await model.poll()
        model.delete(try #require(model.history.first))
        #expect(model.history.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(model.error == nil)
    }

    @Test func dialogThatStartedRunningIsNotDeleted() async throws {
        let file = try saveDialog()
        let model = model()
        await model.poll()
        let item = try #require(model.history.first)
        try running(dialog)
        model.delete(item)
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(model.error == "This dialog is running and cannot be deleted")
    }

    @Test func dialogThatStartedRunningIsNotResumedTwice() async throws {
        try saveDialog()
        let model = model()
        await model.poll()
        let item = try #require(model.history.first)
        try running(dialog)
        model.resume(item)
        #expect(host.resumed.isEmpty)
    }

    @Test func showModeHidesHistoryAtOnce() async throws {
        try saveDialog()
        let model = model()
        await model.poll()
        model.setShowMode(true)
        #expect(model.history.isEmpty)
        await model.poll()
        #expect(model.history.isEmpty)
        model.setShowMode(false)
        await model.poll()
        #expect(model.history.map(\.id) == [dialog])
    }
}
