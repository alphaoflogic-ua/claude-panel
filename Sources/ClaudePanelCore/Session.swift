import Foundation

public enum SessionStatus: Sendable, Equatable {
    case busy, shell, idle, waiting, unknown

    init(raw: String?) {
        switch raw {
        case "busy": self = .busy
        case "shell": self = .shell
        case "idle": self = .idle
        case "waiting": self = .waiting
        default: self = .unknown
        }
    }
}

public enum ProfileRef: Sendable, Hashable {
    case defaultProfile
    case slot(Int)
}

public struct Session: Sendable, Identifiable, Equatable {
    public let pid: Int32
    public let sessionId: String
    public let cwd: String
    public let name: String?
    public let nameSource: String?
    public let status: SessionStatus
    public let statusUpdatedAt: Date
    public let profile: ProfileRef

    public var id: String { sessionId }
}

public enum SessionSection: Sendable {
    case waitingForYou, working
}

public func section(for status: SessionStatus) -> SessionSection {
    switch status {
    case .waiting, .idle: .waitingForYou
    case .busy, .shell, .unknown: .working
    }
}

public func sorted(_ sessions: [Session]) -> [Session] {
    sessions.sorted { a, b in
        if (a.status == .waiting) != (b.status == .waiting) { return a.status == .waiting }
        if a.statusUpdatedAt != b.statusUpdatedAt { return a.statusUpdatedAt > b.statusUpdatedAt }
        return a.sessionId < b.sessionId
    }
}
