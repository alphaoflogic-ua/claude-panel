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

@MainActor @Suite struct PanelModelTests {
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
        let facts = ProcessFacts(startedAt: Date(timeIntervalSince1970: 1_795_536_485), tty: nil)
        return PanelModel(
            home: home.url, configFile: home.url.appending(path: "config.json"), accounts: accounts,
            processes: FakeProcesses(table: [10: facts]), ghostty: screen, writer: screen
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
        try await Task.sleep(for: .milliseconds(200))
        #expect(screen.now.opened == [home.url.path])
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
        model.addBookmark(home.url)
        await model.poll()
        let folder = try #require(model.groups.first?.folders.first)
        model.select(folder)
        try await Task.sleep(for: .milliseconds(200))
        #expect(screen.now.opened.isEmpty)
        #expect(screen.now.activated == 1)
    }

    @Test func missingFolderIsReported() {
        let model = model()
        model.open(Bookmark(id: UUID(), name: "Gone", path: home.url.path + "/gone"))
        #expect(model.error == "Folder \"Gone\" no longer exists")
        #expect(screen.now.opened.isEmpty)
    }

    @Test func damagedConfigIsReportedAndKept() throws {
        let file = try home.write("{broken", to: "config.json")
        let model = model()
        model.update { $0.alwaysOnTop = true }
        #expect(model.error == "Settings file is damaged; changes will not be saved")
        #expect(try String(contentsOf: file, encoding: .utf8) == "{broken")
    }
}
