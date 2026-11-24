import SwiftUI

@main
struct ClaudePanelApp: App {
    @State private var model = PanelModel()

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
