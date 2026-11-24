import Foundation
import Testing
@testable import ClaudePanelCore

@Suite struct GhosttyTests {
    func ghostty(_ runner: FakeRunner, running: Bool = true) -> Ghostty {
        Ghostty(runner: runner, isRunning: { running })
    }
    let ok = CommandResult(status: 0, out: "", err: "")

    @Test func pathIsAnArgument() async throws {
        let runner = FakeRunner(ok)
        let path = #"/tmp/a "b" & c"#
        try await ghostty(runner).openClaude(in: path)
        let call = try #require(await runner.calls.first)
        #expect(call.executable == "/usr/bin/osascript")
        #expect(call.args.last == path)
        #expect(call.args.dropLast().allSatisfy { !$0.contains(path) })
    }

    @Test func focusPassesIdAsArgument() async throws {
        let runner = FakeRunner(ok)
        try await ghostty(runner).focus(id: "ABC-1")
        #expect(await runner.calls.first?.args.last == "ABC-1")
    }

    @Test func parsesTerminals() async throws {
        let out = "id1\u{1F}a | b\nc\u{1E}id2\u{1F}\u{1E}\n"
        let list = try await ghostty(FakeRunner(CommandResult(status: 0, out: out, err: ""))).terminals()
        #expect(list == [GhosttyTerminal(id: "id1", title: "a | b\nc"), GhosttyTerminal(id: "id2", title: "")])
    }

    @Test func notRunningNeverCallsOsascript() async {
        let runner = FakeRunner(ok)
        let target = ghostty(runner, running: false)
        await #expect(throws: GhosttyError.notRunning) { try await target.terminals() }
        await #expect(throws: GhosttyError.notRunning) { try await target.focus(id: "x") }
        await #expect(throws: GhosttyError.notRunning) { try await target.activate() }
        #expect(await runner.calls.isEmpty)
    }

    @Test func mapsMinus1743ToNotPermitted() async {
        let denied = FakeRunner(CommandResult(status: 1, out: "", err: "execution error: Not authorized to send Apple events to Ghostty. (-1743)\n"))
        await #expect(throws: GhosttyError.notPermitted) { try await ghostty(denied).terminals() }
        let other = FakeRunner(CommandResult(status: 1, out: "", err: "boom (-1728)\n"))
        await #expect(throws: GhosttyError.failed("boom (-1728)")) { try await ghostty(other).terminals() }
    }
}
