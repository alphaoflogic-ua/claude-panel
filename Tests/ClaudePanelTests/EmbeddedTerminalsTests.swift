import AppKit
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
        #expect(terminals.selectedTTY == tty)
        terminals.selected = nil
        #expect(terminals.selectedTTY == nil)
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

    @Test func resumeTypesTheDialogId() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let out = folder.appending(path: "out")
        let terminals = EmbeddedTerminals(command: "print -r -- > out")
        terminals.resume(sessionId: "11111111-1111-4111-8111-111111111111", path: folder.path)
        try await wait { (try? String(contentsOf: out, encoding: .utf8))?.contains("1111") == true }
        #expect(try String(contentsOf: out, encoding: .utf8) == "--resume 11111111-1111-4111-8111-111111111111\n")
        terminals.closeAll()
        try await wait { terminals.tabs.isEmpty }
    }

    @Test func openAndNewTabsFollowTheColorScheme() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var look = GhosttyLook()
        look.opacity = 0.9
        look.dark.background = RGB(red: 0x23, green: 0x25, blue: 0x29)
        look.dark.foreground = RGB(red: 0xBC, green: 0xBD, blue: 0xC0)
        look.light.background = RGB(red: 0xFA, green: 0xF4, blue: 0xF2)
        look.light.foreground = RGB(red: 0x29, green: 0x24, blue: 0x2A)
        let terminals = EmbeddedTerminals(command: "true", look: look)
        func colors(_ index: Int) -> [NSColor] {
            let view = terminals.tabs[index].view
            return [view.nativeBackgroundColor, view.nativeForegroundColor]
        }
        let dark = [NSColor(look.dark.background!).withAlphaComponent(0.9), NSColor(look.dark.foreground!)]
        let light = [NSColor(look.light.background!).withAlphaComponent(0.9), NSColor(look.light.foreground!)]

        terminals.open(path: folder.path)
        #expect(colors(0) == dark && terminals.background == dark[0])
        terminals.setColorScheme(.light)
        #expect(colors(0) == light && terminals.background == light[0])
        terminals.openShell()
        #expect(colors(1) == light)
        terminals.setColorScheme(.dark)
        #expect(colors(0) == dark && colors(1) == dark)
        try await Task.sleep(for: .seconds(1))
        terminals.closeAll()
        try await wait { terminals.tabs.isEmpty }
    }

    @Test func runningProgramsAreToldTheColorScheme() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        func report(_ name: String) -> String? { try? String(contentsOf: folder.appending(path: name), encoding: .utf8) }
        let terminals = EmbeddedTerminals(
            command: #"printf '\e[?2031h\e[?996n'; for n in 1 2; do read -rsk 9 r; print -rn -- "${r[2,-1]}" > $n; done"#
        )
        terminals.open(path: folder.path)
        try await wait { report("1")?.isEmpty == false }
        #expect(report("1") == "[?997;1n")
        terminals.setColorScheme(.light)
        try await wait { report("2")?.isEmpty == false }
        #expect(report("2") == "[?997;2n")
        try FileManager.default.removeItem(at: folder.appending(path: "1"))
        terminals.open(path: folder.path)
        try await wait { report("1")?.isEmpty == false }
        #expect(report("1") == "[?997;2n")
        terminals.closeAll()
        try await wait { terminals.tabs.isEmpty }
    }

    @Test(arguments: [#"\e]52;c;?\a"#, #"\e G\e]52;c;?\a"#]) func outputCannotReadTheClipboard(query: String) async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let out = folder.appending(path: "out")
        // The device attributes asked for last show that the terminal does answer.
        let terminals = EmbeddedTerminals(
            command: #"sleep 1; printf '\#(query)\e F\e[c'; sleep 1; r=; while read -rs -t 1 -k 1 c; do r+=$c; done; print -rn -- "$r" > out"#
        )
        terminals.open(path: folder.path)
        try await wait { (try? String(contentsOf: out, encoding: .isoLatin1))?.isEmpty == false }
        let reply = try String(contentsOf: out, encoding: .isoLatin1)
        // Not `#expect` on the reply itself: a failure would print the clipboard.
        let answered = reply.contains("[?"), leaked = reply.contains("]52;") || reply.contains("\u{9d}52;")
        #expect(answered)
        #expect(!leaked)
        terminals.closeAll()
        try await wait { terminals.tabs.isEmpty }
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
