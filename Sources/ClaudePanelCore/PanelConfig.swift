import Foundation

public struct Bookmark: Codable, Sendable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    public var path: String

    public init(id: UUID, name: String, path: String) {
        self.id = id
        self.name = name
        self.path = path
    }
}

public struct PanelConfig: Codable, Sendable, Equatable {
    public var bookmarks: [Bookmark] = []
    public var hiddenProjects: [String] = []
    public var accountNames: [String: String] = [:]
    public var alwaysOnTop = false
    public var showMode = false

    public init() {}

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        bookmarks = try values.decodeIfPresent([Bookmark].self, forKey: .bookmarks) ?? []
        hiddenProjects = try values.decodeIfPresent([String].self, forKey: .hiddenProjects) ?? []
        accountNames = try values.decodeIfPresent([String: String].self, forKey: .accountNames) ?? [:]
        alwaysOnTop = try values.decodeIfPresent(Bool.self, forKey: .alwaysOnTop) ?? false
        showMode = try values.decodeIfPresent(Bool.self, forKey: .showMode) ?? false
    }
}

public struct ConfigStore: Sendable {
    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func load() throws -> PanelConfig {
        guard FileManager.default.fileExists(atPath: file.path) else { return PanelConfig() }
        return try JSONDecoder().decode(PanelConfig.self, from: Data(contentsOf: file))
    }

    public func save(_ config: PanelConfig) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}

public func folderLabel(cwd: String, config: PanelConfig, home: String) -> String {
    if config.showMode {
        return config.bookmarks.first { $0.path == cwd }?.name ?? "Folder"
    }
    if cwd == home { return "~" }
    return cwd.hasPrefix(home + "/") ? "~" + cwd.dropFirst(home.count) : cwd
}
