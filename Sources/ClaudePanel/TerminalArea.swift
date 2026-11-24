import SwiftTerm
import SwiftUI

struct TerminalArea: View {
    let terminals: EmbeddedTerminals

    var body: some View {
        if let view = terminals.selectedView {
            TerminalContainer(terminal: view).padding(.horizontal, 10).padding(.vertical, 8)
                .background(SwiftUI.Color(nsColor: view.nativeBackgroundColor))
        } else {
            ContentUnavailableView("No session open", systemImage: "terminal", description: Text("Choose a folder on the left"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct TerminalContainer: NSViewRepresentable {
    let terminal: LocalProcessTerminalView

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ container: NSView, context: Context) {
        guard terminal.superview !== container else { return }
        container.subviews.forEach { $0.removeFromSuperview() }
        terminal.frame = container.bounds
        terminal.autoresizingMask = [.width, .height]
        container.addSubview(terminal)
        DispatchQueue.main.async { terminal.window?.makeFirstResponder(terminal) }
    }
}
