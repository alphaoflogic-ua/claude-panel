import CryptoKit
import Foundation

public struct AccountRef: Sendable, Equatable {
    public let number: Int
    public let active: Bool
    /// Hash of the account, stable across `cswap swap`. Never the email itself.
    public let identity: String
}

/// For the settings window only. Never store, log or pass to the main window.
public struct AccountDetails: Sendable {
    public let ref: AccountRef
    public let email: String
    public let organizationName: String?
}

public enum AccountsError: Error, Equatable {
    case listFailed
}

public protocol AccountSource: Sendable {
    func refs() async throws -> [AccountRef]
    func details() async throws -> [AccountDetails]
}

public struct CswapAccounts: AccountSource {
    private let executable: String
    private let runner: any CommandRunning

    public init(home: URL, runner: any CommandRunning = SystemCommandRunner()) {
        executable = home.appending(path: ".local/bin/cswap").path
        self.runner = runner
    }

    public func refs() async throws -> [AccountRef] {
        try await details().map(\.ref)
    }

    public func details() async throws -> [AccountDetails] {
        let result = try await runner.run(executable, ["list", "--json"])
        // cswap output and decoding errors can contain emails, so neither is passed on.
        guard result.status == 0, let list = try? JSONDecoder().decode(List.self, from: Data(result.out.utf8)) else {
            throw AccountsError.listFailed
        }
        return list.accounts.map { account in
            let key = account.email + "|" + (account.organizationUuid ?? "")
            let identity = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
            return AccountDetails(
                ref: AccountRef(number: account.number, active: account.active ?? false, identity: identity),
                email: account.email, organizationName: account.organizationName
            )
        }
    }

    private struct List: Decodable {
        let accounts: [Account]
    }

    private struct Account: Decodable {
        let number: Int
        let email: String
        let organizationName: String?
        let organizationUuid: String?
        let active: Bool?
    }
}

public func accountName(profile: ProfileRef, refs: [AccountRef], config: PanelConfig) -> String {
    let ref: AccountRef?
    let fallback: String
    switch profile {
    case .defaultProfile:
        ref = refs.first(where: \.active)
        fallback = ref.map { "Account \($0.number)" } ?? "Account"
    case .slot(let number):
        ref = refs.first { $0.number == number }
        fallback = "Account \(number)"
    }
    let name = ref.flatMap { config.accountNames[$0.identity] }?.trimmingCharacters(in: .whitespaces) ?? ""
    return name.isEmpty ? fallback : name
}
