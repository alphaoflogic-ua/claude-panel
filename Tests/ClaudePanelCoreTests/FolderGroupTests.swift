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
        let folder = groups(["/w/a"], sessions: running).first?.folders.first
        #expect(folder?.sessions.map(\.id) == ["wait", "busy"])
    }

    @Test func folderWithoutSessionsHasNone() {
        #expect(groups(["/x"]).first?.folders.first?.sessions.isEmpty == true)
    }
}
