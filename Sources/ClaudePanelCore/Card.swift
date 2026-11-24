import Foundation

public struct Card: Sendable, Identifiable, Equatable {
    public let session: Session
    public let title: String?
    public let name: String
    public let folder: String
    public let account: String
    public let status: String
    public let phrase: String?

    public var id: String { session.id }
}

public func makeCard(
    session: Session, info: TranscriptInfo, refs: [AccountRef], config: PanelConfig, home: String
) -> Card {
    Card(
        session: session, title: info.title,
        name: config.showMode ? "Session" : displayName(session: session, info: info),
        folder: folderLabel(cwd: session.cwd, config: config, home: home),
        account: accountName(profile: session.profile, refs: refs, config: config),
        status: statusLabel(session.status),
        phrase: config.showMode ? nil : info.lastPhrase
    )
}

public func statusLabel(_ status: SessionStatus) -> String {
    switch status {
    case .waiting: "Needs an answer"
    case .idle: "Your turn"
    case .busy: "Working"
    case .shell: "Background command"
    case .unknown: "Unknown"
    }
}

public enum PanelError: Error, Equatable {
    case settingsDamaged
    case folderMissing(String)
}

public func errorText(_ error: any Error, showMode: Bool) -> String {
    switch error {
    case GhosttyError.notRunning: "Ghostty is not running"
    case GhosttyError.notPermitted:
        "Allow Claude Panel to control Ghostty in System Settings > Privacy & Security > Automation"
    case GhosttyError.failed(let text): showMode ? "Ghostty reported an error" : "Ghostty: \(text)"
    case AccountsError.listFailed: "Could not read accounts from cswap"
    case PanelError.settingsDamaged: "Settings file is damaged; changes will not be saved"
    case PanelError.folderMissing(let name): "Folder \"\(name)\" no longer exists"
    default: showMode ? "Something went wrong" : error.localizedDescription
    }
}
