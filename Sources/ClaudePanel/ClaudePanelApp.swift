import AppKit
import ClaudePanelCore
import SwiftUI

@main
struct ClaudePanelApp: App {
    @State private var model = PanelModel(
        home: FileManager.default.homeDirectoryForCurrentUser,
        configFile: URL.applicationSupportDirectory.appending(path: "claude-panel/config.json"),
        accounts: CswapAccounts(home: FileManager.default.homeDirectoryForCurrentUser),
        processes: SystemProcessReader(),
        ghostty: Ghostty(isRunning: {
            !NSRunningApplication.runningApplications(withBundleIdentifier: Ghostty.bundleIdentifier).isEmpty
        }),
        writer: TTYTitleWriter()
    )

    var body: some Scene {
        Window("Claude", id: "panel") {
            PanelView(model: model)
        }
        .defaultSize(width: 300, height: 640)
        .windowResizability(.contentSize)
        .windowLevel(model.config.alwaysOnTop ? .floating : .normal)

        Settings {
            SettingsView(model: model)
        }
    }
}
