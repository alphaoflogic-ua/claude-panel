import Foundation
import Observation

@MainActor @Observable
public final class PanelModel {
    public private(set) var waiting: [Card] = []
    public private(set) var working: [Card] = []
    public private(set) var groups: [FolderGroup] = []
    public var error: String? {
        (configError ?? actionError ?? accountsError).map { errorText($0, showMode: config.showMode) }
    }

    public private(set) var config = PanelConfig()
    public var canSave: Bool { configError == nil }

    private var configError: (any Error)?
    private var actionError: (any Error)?
    private var accountsError: (any Error)?

    @ObservationIgnored public let accounts: any AccountSource
    @ObservationIgnored private let home: URL
    @ObservationIgnored private let configStore: ConfigStore
    @ObservationIgnored private let sessions: SessionStore
    @ObservationIgnored private let transcripts: TranscriptReader
    @ObservationIgnored private let processes: any ProcessReading
    @ObservationIgnored private let host: any TerminalHosting
    @ObservationIgnored private let locator: TabLocator
    private var refs: [AccountRef] = []
    private var mappings: [FolderMapping] = []
    private var projects: [Bookmark] = []
    @ObservationIgnored private var snapshot: [(session: Session, info: TranscriptInfo)] = []
    @ObservationIgnored private var opening: Set<UUID> = []
    @ObservationIgnored private var lastRefresh = Date.distantPast
    @ObservationIgnored private var started = false

    public init(
        home: URL, configFile: URL, accounts: any AccountSource, processes: any ProcessReading,
        ghostty: any GhosttyControlling, writer: any TitleWriting, host: any TerminalHosting
    ) {
        self.home = home
        self.accounts = accounts
        self.processes = processes
        self.host = host
        configStore = ConfigStore(file: configFile)
        sessions = SessionStore(home: home, processes: processes)
        transcripts = TranscriptReader(home: home)
        locator = TabLocator(ghostty: ghostty, processes: processes, writer: writer)
        do {
            config = try configStore.load()
        } catch {
            configError = PanelError.settingsDamaged
        }
    }

    public func start() {
        guard !started else { return }
        started = true
        _ = Task {
            while true {
                await poll()
                try await Task.sleep(for: .seconds(2))
            }
        }
        _ = Task {
            while true {
                let succeeded = await refreshAccounts()
                try await Task.sleep(for: .seconds(succeeded ? 300 : 30))
            }
        }
    }

    /// cswap spends a limited usage API budget, so this is not called more often than needed.
    public func refreshAccountsIfStale() async {
        guard started, Date().timeIntervalSince(lastRefresh) > 30 else { return }
        await refreshAccounts()
    }

    @discardableResult
    public func refreshAccounts() async -> Bool {
        lastRefresh = Date()
        do {
            refs = try await accounts.refs()
            mappings = try await accounts.mappings()
            let roots = mappings.map { URL(filePath: $0.path) } + [home.appending(path: "projects")]
            projects = await Task.detached { discoverProjects(roots: roots) }.value
            accountsError = nil
            rebuild()
            return true
        } catch {
            accountsError = error
            return false
        }
    }

    public func update(_ change: (inout PanelConfig) -> Void) {
        guard canSave else { return }
        var next = config
        change(&next)
        do {
            try configStore.save(next)
            config = next
            rebuild()
        } catch {
            actionError = error
        }
    }

    public func select(_ folder: FolderItem) {
        if host.showTerminal(inFolder: folder.bookmark.path) { return }
        if let running = folder.sessions.first { reveal(running) } else { open(folder.bookmark) }
    }

    public func reveal(_ card: Card) {
        if let tty = processes.facts(pid: card.session.pid)?.tty, host.showTerminal(tty: tty) { return }
        // The session runs outside this window, in Ghostty.
        Task { await run { [locator] in _ = try await locator.reveal(card.session, title: card.title) } }
    }

    public func open(_ bookmark: Bookmark) {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: bookmark.path, isDirectory: &isFolder), isFolder.boolValue else {
            actionError = PanelError.folderMissing(bookmark.name)
            return
        }
        guard opening.insert(bookmark.id).inserted else { return }
        actionError = nil
        host.open(path: bookmark.path)
        Task {
            try? await Task.sleep(for: .seconds(1))
            opening.remove(bookmark.id)
        }
    }

    public func accountName(for bookmark: Bookmark) -> String {
        folderAccount(path: bookmark.path, mappings: mappings, refs: refs, config: config)
    }

    public func addBookmark(_ folder: URL) {
        let path = folder.path(percentEncoded: false)
        let clean = path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
        let bookmark = config.bookmarks.first { $0.path == clean }
            ?? Bookmark(id: UUID(), name: folder.lastPathComponent, path: clean)
        update { config in
            if !config.bookmarks.contains(where: { $0.path == clean }) { config.bookmarks.append(bookmark) }
        }
        open(bookmark)
    }

    public func rename(_ bookmark: Bookmark, to name: String) {
        update { config in
            if let index = config.bookmarks.firstIndex(where: { $0.path == bookmark.path }) {
                config.bookmarks[index].name = name
            } else {
                config.bookmarks.append(Bookmark(id: bookmark.id, name: name, path: bookmark.path))
            }
        }
    }

    /// Found on disk, so it is always listed and cannot be removed.
    public func isIndexed(_ bookmark: Bookmark) -> Bool {
        projects.contains { $0.path == bookmark.path }
    }

    public func remove(_ bookmark: Bookmark) {
        guard !isIndexed(bookmark) else { return }
        update { $0.bookmarks.removeAll { $0.path == bookmark.path } }
    }

    private func run(_ action: @Sendable () async throws -> Void) async {
        do {
            try await action()
            actionError = nil
        } catch {
            report(error)
        }
    }

    func report(_ error: any Error) {
        actionError = error
    }

    func poll() async {
        let store = sessions
        let list = sorted(await Task.detached { store.load() }.value)
        var infos: [String: TranscriptInfo] = [:]
        for session in list {
            infos[session.id] = await transcripts.info(sessionId: session.sessionId, profile: session.profile)
        }
        snapshot = list.map { ($0, infos[$0.id] ?? TranscriptInfo(title: nil, lastPhrase: nil)) }
        rebuild()
    }

    private func rebuild() {
        let cards = snapshot.map {
            makeCard(session: $0.session, info: $0.info, refs: refs, config: config, home: home.path)
        }
        let nextWaiting = cards.filter { section(for: $0.session.status) == .waitingForYou }
        let nextWorking = cards.filter { section(for: $0.session.status) == .working }
        if nextWaiting != waiting { waiting = nextWaiting }
        if nextWorking != working { working = nextWorking }
        var listed = config
        // Project names found on disk can reveal a workplace: show mode lists only the owner's own bookmarks.
        listed.bookmarks = mergedBookmarks(config: config, projects: config.showMode ? [] : projects)
        let nextGroups = folderGroups(cards: cards, mappings: mappings, refs: refs, config: listed)
        if nextGroups != groups { groups = nextGroups }
    }

    public func setShowMode(_ on: Bool) {
        update { $0.showMode = on }
    }
}
