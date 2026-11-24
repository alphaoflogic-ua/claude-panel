import ClaudePanelCore
import Foundation
import Testing
@testable import ClaudePanel

@MainActor @Suite(.serialized) struct EmbeddedTerminalsTests {
    func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "claude panel \(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.resolvingSymlinksInPath()
    }

    func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<150 where !condition() { try await Task.sleep(for: .milliseconds(100)) }
    }

    @Test func typesTheCommandIntoALoginShellInTheFolder() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let out = folder.appending(path: "out")
        let terminals = EmbeddedTerminals(command: "pwd -P > out; [[ -o login ]] && echo login >> out; tty >> out; echo end >> out")
        terminals.open(path: folder.path)
        try await wait { (try? String(contentsOf: out, encoding: .utf8))?.contains("end") == true }
        let lines = try String(contentsOf: out, encoding: .utf8).split(separator: "\n").map(String.init)
        let real = folder.path.hasPrefix("/private") ? folder.path : "/private" + folder.path
        #expect(lines.first == real)
        #expect(lines.contains("login"))
        #expect(terminals.tabs.count == 1)

        let tty = try #require(lines.first { $0.hasPrefix("/dev/tty") })
        terminals.selected = nil
        #expect(terminals.showTerminal(tty: tty))
        #expect(terminals.selected == terminals.tabs[0].id)
        #expect(terminals.showTerminal(tty: "/dev/ttys9999") == false)
        #expect(terminals.showTerminal(inFolder: folder.path))
        terminals.closeAll()
        try await wait { terminals.tabs.isEmpty }
        #expect(terminals.tabs.isEmpty)
    }

    @Test func tabDisappearsWhenItsShellExits() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let terminals = EmbeddedTerminals(command: "exit")
        terminals.open(path: folder.path)
        try await wait { terminals.tabs.isEmpty }
        #expect(terminals.tabs.isEmpty && terminals.selected == nil)
    }

    @Test func plainShellTabsAndSwitching() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let terminals = EmbeddedTerminals(command: "true")
        terminals.open(path: folder.path)
        terminals.openShell()
        #expect(terminals.tabs.map(\.path) == [folder.path, folder.path])
        #expect(terminals.selected == terminals.tabs[1].id)
        terminals.select(index: 0)
        #expect(terminals.selected == terminals.tabs[0].id)
        terminals.select(index: 7)
        #expect(terminals.selected == terminals.tabs[0].id)
        let first = terminals.tabs[0].id
        try await Task.sleep(for: .seconds(1))
        terminals.close(first)
        try await wait { terminals.tabs.count == 1 }
        #expect(terminals.tabs.count == 1 && terminals.selected == terminals.tabs[0].id)
        terminals.closeAll()
        try await wait { terminals.tabs.isEmpty }
        #expect(terminals.tabs.isEmpty)
    }
}
