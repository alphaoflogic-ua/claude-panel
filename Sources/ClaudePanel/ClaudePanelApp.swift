import AppKit
import ClaudePanelCore
import SwiftUI

@main
struct ClaudePanelApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model: PanelModel
    @State private var terminals: EmbeddedTerminals
    @State private var keepAwake = KeepAwake()

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let terminals = EmbeddedTerminals(look: GhosttyLook.load(
            config: home.appending(path: ".config/ghostty/config"),
            themes: URL(filePath: "/Applications/Ghostty.app/Contents/Resources/ghostty/themes")
        ))
        _terminals = State(initialValue: terminals)
        _model = State(initialValue: PanelModel(
            home: home,
            configFile: URL.applicationSupportDirectory.appending(path: "claude-panel/config.json"),
            accounts: CswapAccounts(home: home),
            processes: SystemProcessReader(),
            host: terminals
        ))
        AppDelegate.terminals = terminals
    }

    var body: some Scene {
        Window("Claude", id: "panel") {
            HSplitView {
                PanelView(model: model, keepAwake: keepAwake)
                TerminalArea(terminals: terminals, hideTitles: model.config.showMode).frame(minWidth: 400).layoutPriority(1)
            }
        }
        .defaultSize(width: 1400, height: 900)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Shell Tab") { terminals.openShell() }.keyboardShortcut("t")
            }
            CommandGroup(replacing: .saveItem) {
                Button("Close Tab") { closeTabOrWindow() }
                    .keyboardShortcut("w").disabled(terminals.selected == nil)
            }
            CommandMenu("Tabs") {
                ForEach(1..<10) { number in
                    Button("Tab \(number)") { terminals.select(index: number - 1) }
                        .keyboardShortcut(KeyEquivalent(Character("\(number)")))
                }
            }
        }
        .windowLevel(model.config.alwaysOnTop ? .floating : .normal)

        Settings {
            SettingsView(model: model)
        }
    }

    /// Cmd+W in the settings window must not end a session behind it.
    private func closeTabOrWindow() {
        if let window = NSApp.keyWindow, window !== terminals.selectedView?.window {
            window.performClose(nil)
        } else {
            terminals.selected.map(terminals.close)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static var terminals: EmbeddedTerminals?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let count = Self.terminals?.tabs.count ?? 0
        guard count > 0 else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = count == 1 ? "One session is open" : "\(count) sessions are open"
        alert.informativeText = "Quitting ends them. Claude conversations can be resumed later."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Quit")
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        Self.terminals?.closeAll()
        return .terminateNow
    }
}
