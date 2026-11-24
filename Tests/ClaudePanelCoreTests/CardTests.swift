import Foundation
import Testing
@testable import ClaudePanelCore

@Suite struct CardTests {
    let info = TranscriptInfo(title: "Fix login", lastPhrase: "Done, see auth.swift")
    let session = makeSession(cwd: "/Users/x/work/acme", status: .waiting)

    func card(showMode: Bool) -> Card {
        var config = PanelConfig()
        config.showMode = showMode
        return makeCard(session: session, info: info, refs: [], config: config, home: "/Users/x")
    }

    @Test func normalCardShowsEverything() {
        let card = card(showMode: false)
        #expect(card.name == "Fix login")
        #expect(card.folder == "~/work/acme")
        #expect(card.phrase == "Done, see auth.swift")
        #expect(card.account == "Account")
        #expect(card.status == "Needs an answer")
    }

    @Test func showModeHidesNamePathAndPhrase() {
        let card = card(showMode: true)
        #expect(card.name == "Session")
        #expect(card.folder == "Folder")
        #expect(card.phrase == nil)
    }

    @Test func statusLabels() {
        #expect([SessionStatus.waiting, .idle, .busy, .shell, .unknown].map(statusLabel)
            == ["Needs an answer", "Your turn", "Working", "Background command", "Unknown"])
    }

    @Test func errorTexts() {
        #expect(errorText(GhosttyError.notRunning, showMode: false) == "Ghostty is not running")
        #expect(errorText(GhosttyError.notPermitted, showMode: true)
            == "Allow Claude Panel to control Ghostty in System Settings > Privacy & Security > Automation")
        #expect(errorText(GhosttyError.failed("/Users/x/acme"), showMode: false) == "Ghostty: /Users/x/acme")
        #expect(errorText(GhosttyError.failed("/Users/x/acme"), showMode: true) == "Ghostty reported an error")
        #expect(errorText(AccountsError.listFailed, showMode: false) == "Could not read accounts from cswap")
        #expect(errorText(POSIXError(.EIO), showMode: true) == "Something went wrong")
    }
}
