import AppKit
import ClaudePanelCore
import Observation

@MainActor @Observable
final class PanelModel {
    private(set) var waiting: [Card] = []
    private(set) var working: [Card] = []
    private(set) var error: String?
    private(set) var config = PanelConfig()
    private(set) var canSave = true

    @ObservationIgnored let accounts: any AccountSource
    @ObservationIgnored private let home = FileManager.default.homeDirectoryForCurrentUser
    @ObservationIgnored private let configStore: ConfigStore
    @ObservationIgnored private let sessions: SessionStore
    @ObservationIgnored private let transcripts: TranscriptReader
    @ObservationIgnored private let ghostty: Ghostty
    @ObservationIgnored private let locator: TabLocator
    @ObservationIgnored private var refs: [AccountRef] = []
    @ObservationIgnored private var started = false

    init() {
        let processes = SystemProcessReader()
        accounts = CswapAccounts(home: home)
        configStore = ConfigStore(file: URL.applicationSupportDirectory.appending(path: "claude-panel/config.json"))
        sessions = SessionStore(home: home, processes: processes)
        transcripts = TranscriptReader(home: home)
        ghostty = Ghostty(isRunning: {
            !NSRunningApplication.runningApplications(withBundleIdentifier: Ghostty.bundleIdentifier).isEmpty
        })
        locator = TabLocator(ghostty: ghostty, processes: processes, writer: TTYTitleWriter())
        do {
            config = try configStore.load()
        } catch {
            canSave = false
            self.error = "Settings file is damaged; changes will not be saved"
        }
    }

    func start() {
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
                await refreshAccounts()
                try await Task.sleep(for: .seconds(300))
            }
        }
    }

    func refreshAccounts() async {
        do {
            refs = try await accounts.refs()
        } catch {
            show(error)
        }
    }

    func update(_ change: (inout PanelConfig) -> Void) {
        guard canSave else { return }
        var next = config
        change(&next)
        do {
            try configStore.save(next)
            config = next
        } catch {
            show(error)
        }
    }

    func reveal(_ card: Card) {
        perform { [locator] in _ = try await locator.reveal(card.session, title: card.title) }
    }

    func open(_ bookmark: Bookmark) {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: bookmark.path, isDirectory: &isFolder), isFolder.boolValue else {
            error = "Folder \"\(bookmark.name)\" no longer exists"
            return
        }
        perform { [ghostty] in try await ghostty.openClaude(in: bookmark.path) }
    }

    func addBookmark(_ folder: URL) {
        let path = folder.path(percentEncoded: false)
        let clean = path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
        guard !config.bookmarks.contains(where: { $0.path == clean }) else { return }
        update { $0.bookmarks.append(Bookmark(id: UUID(), name: folder.lastPathComponent, path: clean)) }
    }

    private func perform(_ action: @escaping @Sendable () async throws -> Void) {
        Task {
            do {
                try await action()
                if canSave { error = nil }
            } catch {
                show(error)
            }
        }
    }

    private func show(_ error: any Error) {
        self.error = errorText(error, showMode: config.showMode)
    }

    private func poll() async {
        let store = sessions
        let list = sorted(await Task.detached { store.load() }.value)
        var infos: [String: TranscriptInfo] = [:]
        for session in list {
            infos[session.id] = await transcripts.info(sessionId: session.sessionId, profile: session.profile)
        }
        let cards = list.map {
            makeCard(session: $0, info: infos[$0.id] ?? TranscriptInfo(title: nil, lastPhrase: nil),
                     refs: refs, config: config, home: home.path)
        }
        let nextWaiting = cards.filter { section(for: $0.session.status) == .waitingForYou }
        let nextWorking = cards.filter { section(for: $0.session.status) == .working }
        if nextWaiting != waiting { waiting = nextWaiting }
        if nextWorking != working { working = nextWorking }
    }

    func setShowMode(_ on: Bool) {
        update { $0.showMode = on }
        Task { await poll() }
    }
}
