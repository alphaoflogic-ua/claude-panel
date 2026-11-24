import Foundation
import Testing
@testable import ClaudePanelCore

@Suite struct PanelConfigTests {
    let home: TempHome
    var store: ConfigStore { ConfigStore(file: home.url.appending(path: "a/b/config.json")) }

    init() throws { home = try TempHome() }

    var sample: PanelConfig {
        var config = PanelConfig()
        config.bookmarks = [Bookmark(id: UUID(), name: "Panel", path: "/Users/x/projects/panel")]
        config.accountNames = ["aaa": "Home"]
        config.showMode = true
        config.alwaysOnTop = true
        return config
    }

    @Test func configRoundTrips() throws {
        try store.save(sample)
        let loaded = try store.load()
        #expect(loaded.accountNames == ["aaa": "Home"] && loaded.showMode && loaded.alwaysOnTop)
        #expect(loaded.bookmarks.map(\.name) == ["Panel"])
    }

    @Test func missingFileGivesDefaults() throws {
        #expect(try store.load() == PanelConfig())
    }

    @Test func missingKeysGiveDefaults() throws {
        try home.write(#"{"showMode":true}"#, to: "a/b/config.json")
        var expected = PanelConfig()
        expected.showMode = true
        #expect(try store.load() == expected)
    }

    @Test func corruptFileThrowsAndIsNotOverwritten() throws {
        let file = try home.write("{broken", to: "a/b/config.json")
        #expect(throws: (any Error).self) { try store.load() }
        #expect(try String(contentsOf: file, encoding: .utf8) == "{broken")
    }

    @Test func savedConfigIsPrivate() throws {
        try store.save(sample)
        let attributes = try FileManager.default.attributesOfItem(atPath: home.url.appending(path: "a/b/config.json").path)
        #expect(attributes[.posixPermissions] as? Int == 0o600)
    }

    @Test func folderLabels() {
        var config = sample
        #expect(folderLabel(cwd: "/Users/x/projects/panel", config: config, home: "/Users/x") == "Panel")
        #expect(folderLabel(cwd: "/Users/x/secret", config: config, home: "/Users/x") == "Folder")
        config.showMode = false
        #expect(folderLabel(cwd: "/Users/x/projects/panel", config: config, home: "/Users/x") == "~/projects/panel")
        #expect(folderLabel(cwd: "/Users/xy/a", config: config, home: "/Users/x") == "/Users/xy/a")
        #expect(folderLabel(cwd: "/Users/x", config: config, home: "/Users/x") == "~")
    }
}
