import Foundation

public struct FolderItem: Sendable, Identifiable, Equatable {
    public let bookmark: Bookmark
    public let sessions: [Card]

    public var id: UUID { bookmark.id }
}

public struct FolderGroup: Sendable, Identifiable, Equatable {
    public let id: String
    public let account: String
    public let folders: [FolderItem]
    public var usage = GroupUsage.hidden
}

public func folderGroups(
    cards: [Card], mappings: [FolderMapping], refs: [AccountRef], config: PanelConfig
) -> [FolderGroup] {
    var byNumber: [Int: (account: String, folders: [FolderItem])] = [:]
    if !config.showMode {
        for ref in refs {
            byNumber[ref.number] = (accountName(profile: .slot(ref.number), refs: refs, config: config), [])
        }
    }
    for bookmark in config.bookmarks {
        let profile = folderProfile(path: bookmark.path, mappings: mappings)
        let number = accountNumber(profile: profile, refs: refs)
        let ids = sorted(cards.map(\.session).filter { $0.cwd == bookmark.path }).map(\.id)
        let item = FolderItem(bookmark: bookmark, sessions: ids.compactMap { id in cards.first { $0.id == id } })
        byNumber[number, default: (accountName(profile: profile, refs: refs, config: config), [])].folders.append(item)
    }
    return byNumber.sorted { $0.key < $1.key }.map { number, group in
        FolderGroup(
            id: "account \(number)", account: group.account, folders: group.folders,
            usage: config.showMode ? .hidden : groupUsage(refs.first { $0.number == number })
        )
    }
}

private func groupUsage(_ ref: AccountRef?) -> GroupUsage {
    guard let ref else { return .hidden }
    return ref.usage.map(GroupUsage.known) ?? .unavailable
}

private func accountNumber(profile: ProfileRef, refs: [AccountRef]) -> Int {
    switch profile {
    case .defaultProfile: refs.first(where: \.active)?.number ?? 0
    case .slot(let number): number
    }
}
