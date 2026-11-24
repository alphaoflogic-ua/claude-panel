import CryptoKit
import Foundation

/// Projects under the given roots: repositories, repositories one level down, and plain folders.
public func discoverProjects(roots: [URL]) -> [Bookmark] {
    var seen: Set<String> = []
    var result: [Bookmark] = []
    func add(_ folder: URL, name: String) {
        guard seen.insert(folder.path).inserted else { return }
        result.append(Bookmark(id: stableID(folder.path), name: name, path: folder.path))
    }
    for root in roots {
        if isRepository(root) {
            add(root, name: root.lastPathComponent)
            continue
        }
        for child in subfolders(root) {
            let inner = isRepository(child) ? [] : subfolders(child).filter(isRepository)
            if inner.isEmpty { add(child, name: child.lastPathComponent) }
            for project in inner {
                add(project, name: "\(child.lastPathComponent)/\(project.lastPathComponent)")
            }
        }
    }
    return result
}

public func mergedBookmarks(config: PanelConfig, projects: [Bookmark]) -> [Bookmark] {
    let taken = Set(config.bookmarks.map(\.path) + config.hiddenProjects)
    return config.bookmarks + projects.filter { !taken.contains($0.path) }
}

private func subfolders(_ folder: URL) -> [URL] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    return names
        .filter { !$0.hasPrefix(".") && $0 != "node_modules" }
        .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        .map { folder.appending(path: $0) }
        .filter { (try? FileManager.default.attributesOfItem(atPath: $0.path)[.type] as? FileAttributeType) == .typeDirectory }
}

// A worktree has a `.git` file instead of a folder.
private func isRepository(_ folder: URL) -> Bool {
    FileManager.default.fileExists(atPath: folder.appending(path: ".git").path)
}

private func stableID(_ path: String) -> UUID {
    let b = Array(SHA256.hash(data: Data(path.utf8)))
    return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
}
