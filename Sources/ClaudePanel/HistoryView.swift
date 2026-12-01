import ClaudePanelCore
import SwiftUI

struct HistoryView: View {
    let model: PanelModel
    @State private var query = ""
    @State private var deleting: HistoryItem?

    var body: some View {
        let items = matching(model.history, query: query)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("History").font(.headline).foregroundStyle(.secondary)
                Spacer()
                Text("\(items.count)").font(.caption).foregroundStyle(.tertiary)
            }
            TextField("Search", text: $query).textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(items, content: row)
                }
                // Room for the scroll bar: it is drawn over the content and takes the clicks meant for Delete.
                .padding(.trailing, 20)
            }
            .padding(.trailing, -12)
        }
        .padding(12)
        .alert("Delete this dialog?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { item in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { model.delete(item) }
        } message: { item in
            Text("\"\(item.title)\" will be moved to the Trash and can no longer be resumed.")
        }
    }

    private func row(_ item: HistoryItem) -> some View {
        HStack(spacing: 6) {
            Button { model.resume(item) } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).lineLimit(1)
                    Text("\(folderName(item)) · \(item.modified.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(!item.canOpen)
            .help(item.folder ?? "Folder no longer exists: \(item.recordedFolder)")
            Button("Delete", systemImage: "trash") { deleting = item }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
                .help("Delete")
        }
    }

    private func folderName(_ item: HistoryItem) -> String {
        URL(filePath: item.folder ?? item.recordedFolder).lastPathComponent
    }
}
