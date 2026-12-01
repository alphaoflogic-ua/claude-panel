import CryptoKit
import Foundation

public struct AccountRef: Sendable, Equatable {
    public let number: Int
    public let active: Bool
    /// Hash of the account, stable across `cswap swap`. Never the email itself.
    public let identity: String
    public var usage: AccountUsage?
}

/// For the settings window only. Never store, log or pass to the main window.
public struct AccountDetails: Sendable {
    public let ref: AccountRef
    public let email: String
    public let organizationName: String?
}

public struct FolderMapping: Sendable, Equatable {
    public let path: String
    public let number: Int
}

public enum AccountsError: Error, Equatable {
    case listFailed
}

public protocol AccountSource: Sendable {
    func refs() async throws -> [AccountRef]
    func details() async throws -> [AccountDetails]
    func mappings() async throws -> [FolderMapping]
}

public struct CswapAccounts: AccountSource {
    private let home: URL
    private let executable: String
    private let runner: any CommandRunning

    public init(home: URL, runner: any CommandRunning = SystemCommandRunner()) {
        self.home = home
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
                ref: AccountRef(
                    number: account.number, active: account.active ?? false, identity: identity, usage: account.usage.account
                ),
                email: account.email, organizationName: account.organizationName
            )
        }
    }

    // `cswap map` has no JSON. Everything after the slot number is an email and is dropped.
    public func mappings() async throws -> [FolderMapping] {
        let result = try await runner.run(executable, ["map"])
        guard result.status == 0 else { throw AccountsError.listFailed }
        return result.out.split(separator: "\n").compactMap { line in
            guard let match = line.wholeMatch(of: /\s+(.+) → (\d+): .*/), let number = Int(match.2) else { return nil }
            let path = match.1.hasPrefix("~/") ? home.path + match.1.dropFirst() : String(match.1)
            return FolderMapping(path: path, number: number)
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
        let usage: CswapUsage

        private enum CodingKeys: CodingKey {
            case number, email, organizationName, organizationUuid, active
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            number = try values.decode(Int.self, forKey: .number)
            email = try values.decode(String.self, forKey: .email)
            organizationName = try values.decodeIfPresent(String.self, forKey: .organizationName)
            organizationUuid = try values.decodeIfPresent(String.self, forKey: .organizationUuid)
            active = try values.decodeIfPresent(Bool.self, forKey: .active)
            usage = try CswapUsage(from: decoder)
        }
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

/// The account cswap would pick: the deepest mapped folder that contains `path`, else the active account.
public func folderProfile(path: String, mappings: [FolderMapping]) -> ProfileRef {
    let real = URL(filePath: path).resolvingSymlinksInPath().path
    let mapped = mappings
        .filter { real == $0.path || real.hasPrefix($0.path + "/") }
        .max { $0.path.count < $1.path.count }
    return mapped.map { .slot($0.number) } ?? .defaultProfile
}

public func folderAccount(path: String, mappings: [FolderMapping], refs: [AccountRef], config: PanelConfig) -> String {
    accountName(profile: folderProfile(path: path, mappings: mappings), refs: refs, config: config)
}
