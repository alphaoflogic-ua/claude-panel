import AppKit
import ClaudePanelCore
import Observation
import SwiftTerm

@MainActor @Observable
final class EmbeddedTerminals: TerminalHosting {
    struct Tab: Identifiable {
        let id = UUID()
        let path: String
        let view: PanelTerminalView
        var title: String
    }

    private(set) var tabs: [Tab] = []
    var selected: UUID?

    @ObservationIgnored private let command: String
    @ObservationIgnored private let look: GhosttyLook
    @ObservationIgnored private let processes = SystemProcessReader()

    init(command: String = "claude", look: GhosttyLook = GhosttyLook()) {
        self.command = command
        self.look = look
        opacity = look.opacity
    }

    let opacity: Double

    var selectedView: PanelTerminalView? {
        tabs.first { $0.id == selected }?.view
    }

    /// Types the command into a login shell, so the owner's own `claude` function picks the account.
    func open(path: String) {
        start(path: path).send(txt: command + "\r")
    }

    /// A plain shell in the folder of the current tab, like Cmd+T in Ghostty.
    func openShell() {
        start(path: tabs.first { $0.id == selected }?.path ?? NSHomeDirectory())
    }

    func select(index: Int) {
        if tabs.indices.contains(index) { selected = tabs[index].id }
    }

    func close(_ id: UUID) {
        guard let tab = tabs.first(where: { $0.id == id }) else { return }
        hangUp(tab)
    }

    @discardableResult
    private func start(path: String) -> PanelTerminalView {
        let view = PanelTerminalView(frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        style(view)
        view.processDelegate = self
        let tab = Tab(path: path, view: view, title: URL(filePath: path).lastPathComponent)
        tabs.append(tab)
        selected = tab.id
        let environment = shellEnvironment(from: ProcessInfo.processInfo.environment).map { "\($0.key)=\($0.value)" }
        view.startProcess(executable: "/bin/zsh", environment: environment, execName: "-zsh", currentDirectory: path)
        return view
    }

    func showTerminal(inFolder path: String) -> Bool {
        show { $0.path == path }
    }

    func showTerminal(tty: String) -> Bool {
        show { processes.facts(pid: $0.view.process.shellPid)?.tty == tty }
    }

    /// Hangs up like a closed terminal: an interactive zsh ignores SIGTERM.
    func closeAll() {
        tabs.forEach(hangUp)
    }

    private func hangUp(_ tab: Tab) {
        if tab.view.process.running { kill(tab.view.process.shellPid, SIGHUP) }
    }

    private func show(_ matches: (Tab) -> Bool) -> Bool {
        guard let tab = tabs.last(where: matches) else { return false }
        selected = tab.id
        return true
    }

    private func remove(_ view: TerminalView) {
        tabs.removeAll { $0.view === view }
        if selectedView == nil { selected = tabs.last?.id }
    }

    private func style(_ view: PanelTerminalView) {
        view.copyOnSelect = look.copyOnSelect
        view.changeScrollback(10_000)
        let size = look.fontSize ?? 13
        view.font = look.fontFamily.flatMap { NSFont(name: $0, size: size) ?? NSFontManager.shared.font(withFamily: $0, traits: [], weight: 5, size: size) }
            ?? .monospacedSystemFont(ofSize: size, weight: .regular)
        if let color = look.background { view.nativeBackgroundColor = NSColor(color) }
        if let color = look.foreground { view.nativeForegroundColor = NSColor(color) }
        if look.opacity < 1 { view.backgroundOpacity = look.opacity }
        let palette = (0..<16).compactMap { look.palette[$0] }
        if palette.count == 16 {
            view.installColors(palette.map { Color(red: UInt16($0.red) * 257, green: UInt16($0.green) * 257, blue: UInt16($0.blue) * 257) })
        }
    }
}

extension EmbeddedTerminals: LocalProcessTerminalViewDelegate {
    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        guard let index = tabs.firstIndex(where: { $0.view === source }) else { return }
        tabs[index].title = title
    }
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func processTerminated(source: TerminalView, exitCode: Int32?) { remove(source) }
    func processFailedToStart(source: TerminalView, error: LocalProcessError) { remove(source) }
}

extension NSColor {
    convenience init(_ rgb: RGB) {
        self.init(srgbRed: CGFloat(rgb.red) / 255, green: CGFloat(rgb.green) / 255, blue: CGFloat(rgb.blue) / 255, alpha: 1)
    }
}

final class PanelTerminalView: LocalProcessTerminalView {
    var copyOnSelect = false

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        if copyOnSelect, selectionActive { copy(self) }
    }
}
