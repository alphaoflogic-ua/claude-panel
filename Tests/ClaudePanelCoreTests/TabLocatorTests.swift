import Foundation
import os
import Testing
@testable import ClaudePanelCore

/// Ghostty and the ttys behind it: a title written to a tty shows up in that terminal.
final class FakeScreen: GhosttyControlling, TitleWriting, Sendable {
    struct State {
        var terminals: [GhosttyTerminal]
        var ttyToTerminal: [String: String] = [:]
        var focused: [String] = []
        var activated = 0
        var lookups = 0
        var writes: [String] = []
        var focusFails = false
        var ignoresWrites = false
        var opened: [String] = []
    }
    let state: OSAllocatedUnfairLock<State>

    init(_ state: State) { self.state = OSAllocatedUnfairLock(initialState: state) }
    var now: State { state.withLock { $0 } }

    func terminals() async throws -> [GhosttyTerminal] {
        state.withLock { $0.lookups += 1; return $0.terminals }
    }
    func focus(id: String) async throws {
        try state.withLock {
            if $0.focusFails { throw GhosttyError.failed("focus") }
            $0.focused.append(id)
        }
    }
    func activate() async throws { state.withLock { $0.activated += 1 } }
    func openClaude(in path: String) async throws { state.withLock { $0.opened.append(path) } }

    func write(title: String, tty: String) throws {
        state.withLock { state in
            state.writes.append(title)
            guard !state.ignoresWrites, let id = state.ttyToTerminal[tty],
                  let index = state.terminals.firstIndex(where: { $0.id == id }) else { return }
            state.terminals[index] = GhosttyTerminal(id: id, title: title)
        }
    }
}

@Suite struct TabLocatorTests {
    let session = makeSession(id: "s1", pid: 10)

    func screen(_ titles: [String], change: (inout FakeScreen.State) -> Void = { _ in }) -> FakeScreen {
        var state = FakeScreen.State(terminals: titles.enumerated().map { GhosttyTerminal(id: "t\($0)", title: $1) })
        state.ttyToTerminal = ["/dev/ttys001": "t1"]
        change(&state)
        return FakeScreen(state)
    }

    func locator(_ screen: FakeScreen, tty: String? = "/dev/ttys001") -> TabLocator {
        let processes = FakeProcesses(table: [10: ProcessFacts(startedAt: Date(), tty: tty)])
        return TabLocator(ghostty: screen, processes: processes, writer: screen, pause: .milliseconds(1))
    }

    @Test func uniqueTitleFocusesWithoutMarker() async throws {
        let screen = screen(["~/projects", "◐ Fix login"])
        #expect(try await locator(screen).reveal(session, title: "Fix login"))
        #expect(screen.now.focused == ["t1"])
        #expect(screen.now.writes.isEmpty)
    }

    @Test func duplicateTitlesUseMarker() async throws {
        let screen = screen(["✳ Fix login", "◐ Fix login"])
        #expect(try await locator(screen).reveal(session, title: "Fix login"))
        #expect(screen.now.focused == ["t1"])
        #expect(screen.now.terminals.map(\.title) == ["✳ Fix login", "◐ Fix login"])
        #expect(screen.now.writes.first?.wholeMatch(of: /claude-panel-[0-9a-f]{8}/) != nil)
    }

    @Test func missingTitleUsesMarker() async throws {
        let screen = screen(["~/a", "~/b"])
        #expect(try await locator(screen).reveal(session, title: nil))
        #expect(screen.now.focused == ["t1"])
        #expect(screen.now.terminals[1].title == "~/b")
    }

    @Test func restoresTitleWhenFocusThrows() async {
        let screen = screen(["~/a", "~/b"]) { $0.focusFails = true }
        let target = locator(screen)
        await #expect(throws: GhosttyError.failed("focus")) { try await target.reveal(session, title: nil) }
        #expect(screen.now.terminals[1].title == "~/b")
    }

    @Test func markerNotFoundActivatesOnly() async throws {
        let screen = screen(["~/a", "~/b"]) { $0.ignoresWrites = true }
        #expect(try await locator(screen).reveal(session, title: "Gone") == false)
        #expect(screen.now.activated == 1 && screen.now.focused.isEmpty)
        #expect(screen.now.lookups == 6)
        #expect(screen.now.writes.last == "Gone")
    }

    @Test func cachedTerminalIsReusedWhileItExists() async throws {
        let screen = screen(["~/a", "~/b"])
        let target = locator(screen)
        #expect(try await target.reveal(session, title: nil))
        let writes = screen.now.writes.count
        #expect(try await target.reveal(session, title: nil))
        #expect(screen.now.writes.count == writes)
        #expect(screen.now.focused == ["t1", "t1"])

        screen.state.withLock {
            $0.terminals = [GhosttyTerminal(id: "t9", title: "~/b")]
            $0.ttyToTerminal = ["/dev/ttys001": "t9"]
        }
        #expect(try await target.reveal(session, title: nil))
        #expect(screen.now.focused.last == "t9")
    }

    @Test func concurrentRevealsShareOneSearch() async throws {
        let screen = screen(["~/a", "~/b"])
        let target = locator(screen)
        async let first = target.reveal(session, title: nil)
        async let second = target.reveal(session, title: nil)
        let results = try await [first, second]
        #expect(results == [true, true])
        #expect(screen.now.writes.filter { $0.hasPrefix("claude-panel-") }.count == 1)
        #expect(screen.now.terminals[1].title == "~/b")
    }

    @Test func noTtyActivatesOnly() async throws {
        let screen = screen(["~/a", "~/b"])
        #expect(try await locator(screen, tty: nil).reveal(session, title: nil) == false)
        #expect(screen.now.activated == 1 && screen.now.writes.isEmpty)
    }

    @Test func titleSequenceStripsControlCharacters() {
        #expect(titleSequence("a\u{1B}]2;x\u{07}b\nc\u{9C}d") == "\u{1B}]2;a]2;xbcd\u{07}")
    }

    @Test func writerRejectsOtherPaths() throws {
        let home = try TempHome()
        let file = try home.write("keep", to: "file")
        #expect(throws: (any Error).self) { try TTYTitleWriter().write(title: "x", tty: file.path) }
        #expect(throws: (any Error).self) { try TTYTitleWriter().write(title: "x", tty: "/dev/ttys001/../null") }
        #expect(try String(contentsOf: file, encoding: .utf8) == "keep")
    }
}
