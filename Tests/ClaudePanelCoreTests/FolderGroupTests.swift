import Foundation
import Testing
@testable import ClaudePanelCore

@Suite struct FolderGroupTests {
    let refs = [
        AccountRef(number: 1, active: true, identity: "aaa"),
        AccountRef(number: 2, active: false, identity: "bbb"),
    ]
    let mappings = [FolderMapping(path: "/w", number: 2), FolderMapping(path: "/own", number: 1)]

    func bookmark(_ path: String) -> Bookmark { Bookmark(id: UUID(), name: path, path: path) }

    func groups(_ paths: [String], sessions: [Session] = []) -> [FolderGroup] {
        var config = PanelConfig()
        config.accountNames = ["aaa": "Home", "bbb": "Home"]
        config.bookmarks = paths.map(bookmark)
        let info = TranscriptInfo(title: nil, lastPhrase: nil)
        let cards = sessions.map { makeCard(session: $0, info: info, refs: refs, config: config, home: "/Users/x") }
        return folderGroups(cards: cards, mappings: mappings, refs: refs, config: config)
    }

    @Test func groupsByAccountEvenWithEqualNames() {
        let result = groups(["/w/a", "/x", "/w/b", "/own"])
        #expect(result.map(\.account) == ["Home", "Home"])
        #expect(result.map { $0.folders.map(\.bookmark.path) } == [["/x", "/own"], ["/w/a", "/w/b"]])
        #expect(Set(result.map(\.id)).count == 2)
    }

    @Test func runningSessionIsAttachedToItsFolder() {
        let running = [
            makeSession(id: "busy", cwd: "/w/a", status: .busy, updated: Date(timeIntervalSince1970: 9)),
            makeSession(id: "wait", cwd: "/w/a", status: .waiting, updated: Date(timeIntervalSince1970: 1)),
            makeSession(id: "sub", cwd: "/w/a/sub"),
        ]
        let folder = groups(["/w/a"], sessions: running).last?.folders.first
        #expect(folder?.sessions.map(\.id) == ["wait", "busy"])
    }

    @Test func folderWithoutSessionsHasNone() {
        #expect(groups(["/x"]).first?.folders.first?.sessions.isEmpty == true)
    }

    func usageGroups(showMode: Bool) -> [FolderGroup] {
        let usage = AccountUsage(
            windows: [UsageWindow(name: "5h", percent: 2, resetsAt: nil)], models: [], measuredAt: nil, isCurrent: true
        )
        let refs = [
            AccountRef(number: 1, active: true, identity: "aaa", usage: usage),
            AccountRef(number: 2, active: false, identity: "bbb"),
        ]
        var config = PanelConfig()
        config.bookmarks = [bookmark("/x")]
        config.showMode = showMode
        return folderGroups(cards: [], mappings: mappings, refs: refs, config: config)
    }

    @Test func everyAccountIsListedWithItsUsage() {
        let result = usageGroups(showMode: false)
        #expect(result.map(\.account) == ["Account 1", "Account 2"])
        #expect(result.map(\.folders.count) == [1, 0])
        guard case .known(let usage) = result.first?.usage else {
            Issue.record("usage of account 1 is missing")
            return
        }
        #expect(usage.windows.map(\.percent) == [2])
        #expect(result.last?.usage == .unavailable)
    }

    @Test func showModeHidesUsageAndAccountsWithoutFolders() {
        let result = usageGroups(showMode: true)
        #expect(result.map(\.account) == ["Account 1"])
        #expect(result.map(\.usage) == [.hidden])
    }

    @Test func usageIsNotReportedMissingBeforeAccountsAreRead() {
        var config = PanelConfig()
        config.bookmarks = [bookmark("/x")]
        #expect(folderGroups(cards: [], mappings: [], refs: [], config: config).map(\.usage) == [.hidden])
    }
}
