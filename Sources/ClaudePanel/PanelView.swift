import AppKit
import ClaudePanelCore
import SwiftUI

struct PanelView: View {
    let model: PanelModel
    @Bindable var keepAwake: KeepAwake
    @State private var pickingFolder = false
    @State private var renaming: Bookmark?
    @State private var newName = ""
    @State private var expanded: Set<String> = []

    var body: some View {
        GeometryReader { area in
            VStack(spacing: 0) {
                lists
                if !model.config.showMode {
                    Divider()
                    HistoryView(model: model).frame(height: area.size.height / 3)
                }
            }
        }
        .frame(minWidth: 220, idealWidth: 260, maxWidth: 360, minHeight: 300)
        .toolbar {
            Toggle("Always on top", systemImage: "pin", isOn: model.binding(\.alwaysOnTop))
            caffeinateButton
            Toggle("Show mode", systemImage: "eye.slash", isOn: Binding(
                get: { model.config.showMode }, set: { model.setShowMode($0) }
            ))
            SettingsLink { Label("Accounts", systemImage: "person.crop.circle") }
        }
        .fileImporter(isPresented: $pickingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let folder) = result { model.addBookmark(folder) }
        }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { saveName() }
        }
        .onAppear { model.start() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.refreshAccountsIfStale() }
        }
    }

    /// The system toggle look barely changes when on, and the state is the whole point.
    private var caffeinateButton: some View {
        Button { keepAwake.isOn.toggle() } label: {
            Text("Caffeinate")
                .fontWeight(keepAwake.isOn ? .semibold : .regular)
                .foregroundStyle(keepAwake.isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(keepAwake.isOn ? AnyShapeStyle(.orange) : AnyShapeStyle(.clear), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(keepAwake.isOn ? "The Mac does not sleep while idle" : "Keep the Mac from sleeping while idle")
        .accessibilityAddTraits(keepAwake.isOn ? .isSelected : [])
    }

    private var lists: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let error = model.error {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
                sessions("Waiting for you", model.waiting, empty: "Nothing is waiting")
                sessions("Working", model.working, empty: "Nothing is running")
                bookmarks
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func sessions(_ title: String, _ cards: [Card], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            header(title)
            if cards.isEmpty {
                Text(empty).font(.caption).foregroundStyle(.tertiary)
            }
            ForEach(cards) { card in
                Button { model.reveal(card) } label: { CardView(card: card, isActive: model.isActive(card)) }
                    .buttonStyle(.plain)
            }
        }
    }

    private var bookmarks: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(model.groups) { group in
                VStack(alignment: .leading, spacing: 4) {
                    groupHeader(group)
                    UsageView(usage: group.usage).padding(.leading, 14)
                    if expanded.contains(group.id) {
                        ForEach(group.folders) { folder in row(folder).padding(.leading, 14) }
                    }
                }
            }
            Button("Folder", systemImage: "plus") { pickingFolder = true }
                .disabled(!model.canSave)
        }
    }

    private func row(_ folder: FolderItem) -> some View {
        Button { model.select(folder) } label: {
            HStack {
                Label(folder.bookmark.name, systemImage: "folder").lineLimit(1)
                Spacer()
                if let running = folder.sessions.first {
                    Text(running.status).font(.caption)
                        .foregroundStyle(running.session.status == .waiting ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 3)
        .contextMenu {
            Button("New session") { model.open(folder.bookmark) }
            Button("Rename…") {
                newName = folder.bookmark.name
                renaming = folder.bookmark
            }
            if !model.isIndexed(folder.bookmark) {
                Button("Remove", role: .destructive) { model.remove(folder.bookmark) }
            }
        }
    }

    private func groupHeader(_ group: FolderGroup) -> some View {
        let isOpen = expanded.contains(group.id)
        return Button {
            if isOpen { expanded.remove(group.id) } else { expanded.insert(group.id) }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right").font(.caption).rotationEffect(.degrees(isOpen ? 90 : 0))
                header(group.account)
                Spacer()
                Text("\(group.folders.count)").font(.caption).foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func header(_ text: String) -> some View {
        Text(text).font(.headline).foregroundStyle(.secondary)
    }

    private func saveName() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        if let bookmark = renaming, !name.isEmpty { model.rename(bookmark, to: name) }
    }
}

private struct CardView: View {
    let card: Card
    let isActive: Bool

    private var needsAnswer: Bool { card.session.status == .waiting }

    private var fill: AnyShapeStyle {
        if needsAnswer { return AnyShapeStyle(.orange.opacity(0.18)) }
        return isActive ? AnyShapeStyle(.tint.opacity(0.25)) : AnyShapeStyle(.quaternary.opacity(0.5))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(card.name).fontWeight(.medium).lineLimit(1)
            Text(card.account).lineLimit(1)
            Text(card.folder).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            Text(card.status).font(.caption).foregroundStyle(needsAnswer ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            if let phrase = card.phrase {
                Text(phrase).font(.caption).lineLimit(2)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill, in: .rect(cornerRadius: 8))
        .overlay {
            if isActive { RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 2) }
        }
        .contentShape(.rect)
    }
}

extension PanelModel {
    func binding(_ key: WritableKeyPath<PanelConfig, Bool> & Sendable) -> Binding<Bool> {
        Binding(get: { self.config[keyPath: key] }, set: { value in self.update { $0[keyPath: key] = value } })
    }
}
