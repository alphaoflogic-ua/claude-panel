import SwiftUI

struct TerminalArea: View {
    let terminals: EmbeddedTerminals
    let hideTitles: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        content.onChange(of: colorScheme, initial: true) {
            terminals.setColorScheme(colorScheme == .dark ? .dark : .light)
        }
    }

    @ViewBuilder private var content: some View {
        if let view = terminals.selectedView {
            VStack(spacing: 0) {
                if terminals.tabs.count > 1 { tabBar }
                // A branch name can reveal a workplace as much as a path.
                if !hideTitles, let place = terminals.place { placeBar(place) }
                TerminalContainer(terminal: view).padding(.horizontal, 10).padding(.vertical, 8)
                    .background(Color(nsColor: terminals.background ?? view.nativeBackgroundColor).opacity(terminals.opacity))
            }
            .background(WindowBlur(active: terminals.opacity < 1))
        } else {
            ContentUnavailableView("No session open", systemImage: "terminal", description: Text("Choose a project on the left"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func placeBar(_ place: EmbeddedTerminals.Place) -> some View {
        HStack(spacing: 8) {
            Label(place.branch, systemImage: "arrow.triangle.branch").fontWeight(.semibold).foregroundStyle(.tint)
            Text(place.folder).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .font(.caption)
        .lineLimit(1)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(.bar)
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(Array(terminals.tabs.enumerated()), id: \.element.id) { index, tab in
                HStack(spacing: 4) {
                    Text(hideTitles ? "Session \(index + 1)" : tab.title).lineLimit(1)
                    Button("Close", systemImage: "xmark") { terminals.close(tab.id) }
                        .labelStyle(.iconOnly).buttonStyle(.plain).font(.caption2)
                }
                .font(.caption)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .frame(maxWidth: 200)
                .background(tab.id == terminals.selected ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 6))
                .contentShape(.rect)
                .onTapGesture { terminals.selected = tab.id }
            }
            Spacer(minLength: 0)
        }
        .padding(4)
        .background(.bar)
    }
}

private struct TerminalContainer: NSViewRepresentable {
    let terminal: PanelTerminalView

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

private struct WindowBlur: NSViewRepresentable {
    let active: Bool

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .underWindowBackground
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.isHidden = !active
    }
}
