import ClaudePanelCore
import SwiftUI

struct SettingsView: View {
    let model: PanelModel
    @State private var details: [AccountDetails] = []
    @State private var failure: String?

    var body: some View {
        Form {
            if let failure {
                Text(failure).foregroundStyle(.red)
            }
            if model.config.showMode {
                Text("Accounts are hidden in show mode").foregroundStyle(.secondary)
            }
            ForEach(model.config.showMode ? [] : details, id: \.ref.identity) { account in
                VStack(alignment: .leading, spacing: 6) {
                    Text([account.email, account.organizationName].compactMap(\.self).joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                    TextField("Name", text: name(for: account.ref.identity), prompt: Text("Account \(account.ref.number)"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 320)
        .disabled(!model.canSave)
        .onAppear { Task { await load() } }
        .onDisappear {
            details = []
            Task { await model.refreshAccounts() }
        }
    }

    private func load() async {
        do {
            details = try await model.accounts.details()
            failure = nil
        } catch {
            failure = errorText(error, showMode: false)
        }
    }

    private func name(for identity: String) -> Binding<String> {
        Binding(
            get: { model.config.accountNames[identity] ?? "" },
            set: { value in model.update { $0.accountNames[identity] = value.isEmpty ? nil : value } }
        )
    }
}
