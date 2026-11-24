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
    var shownFolders: [String] = []
    var shownTTYs: [String] = []
    var folders: Set<String> = []
    var ttys: Set<String> = []

    func open(path: String) { opened.append(path) }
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
    let screen = FakeScreen(FakeScreen.State(terminals: []))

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
            processes: FakeProcesses(table: [10: facts]), ghostty: screen, writer: screen, host: host
        )
    }

    @Test func showModeHidesCardsAtOnce() async {
        let model = model()
        await model.poll()
        #expect(model.working.map(\.name) == ["acme"])
        model.setShowMode(true)
        #expect(model.working.map(\.name) == ["Session"])
        #expect(model.working.map(\.folder) == ["Folder"])
    }

    @Test func showModeHidesDetailsOfAnErrorAlreadyShown() async throws {
        screen.state.withLock { $0.terminals = [GhosttyTerminal(id: "t", title: "x")] }
        let model = model()
        model.report(GhosttyError.failed("/Users/x/acme"))
        #expect(model.error == "Ghostty: /Users/x/acme")
        model.setShowMode(true)
        #expect(model.error == "Ghostty reported an error")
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
        #expect(screen.now.opened.isEmpty)
    }

    @Test func bookmarkShowsTheAccountOfItsFolder() async {
        let model = model()
        await model.refreshAccounts()
        #expect(model.accountName(for: Bookmark(id: UUID(), name: "Acme", path: "/tmp/acme")) == "Account 2")
        #expect(model.accountName(for: Bookmark(id: UUID(), name: "Other", path: "/tmp/other")) == "Account 1")
    }

    @Test func folderClickShowsRunningSessionInsteadOfOpening() async throws {
        let model = model()
        let path = home.url.path
        try home.write("""
        {"pid":10,"sessionId":"s1","cwd":"\(path)","kind":"interactive","status":"idle","procStart":"Tue Nov 24 16:08:05 2026"}
        """, to: ".claude/sessions/10.json")
        model.update { $0.bookmarks = [Bookmark(id: UUID(), name: "Home", path: path)] }
        await model.poll()
        let folder = try #require(model.groups.first?.folders.first)
        model.select(folder)
        try await Task.sleep(for: .milliseconds(1500))
        #expect(host.opened.isEmpty)
        #expect(screen.now.activated == 1)
    }

    @Test func sessionInsideTheWindowIsShownThere() async {
        host.ttys = ["/dev/ttys005"]
        let model = model()
        await model.poll()
        model.reveal(model.working[0])
        #expect(host.shownTTYs == ["/dev/ttys005"])
        #expect(screen.now.lookups == 0 && screen.now.activated == 0)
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
}
