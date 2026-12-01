import Foundation

/// Reads `HEAD` directly, so no `git` process runs every few seconds.
public func gitBranch(in folder: String) -> String? {
    var dir = URL(filePath: folder).standardizedFileURL
    while true {
        let dotGit = dir.appending(path: ".git")
        if let gitDir = gitDirectory(dotGit, in: dir),
           let head = try? String(contentsOf: gitDir.appending(path: "HEAD"), encoding: .utf8) {
            return branchName(head: head)
        }
        let parent = dir.deletingLastPathComponent()
        if parent.path == dir.path { return nil }
        dir = parent
    }
}

/// A worktree or submodule has a `.git` file pointing at its real git folder.
private func gitDirectory(_ dotGit: URL, in dir: URL) -> URL? {
    var isFolder: ObjCBool = false
    guard FileManager.default.fileExists(atPath: dotGit.path, isDirectory: &isFolder) else { return nil }
    if isFolder.boolValue { return dotGit }
    guard let text = try? String(contentsOf: dotGit, encoding: .utf8),
          let line = text.split(separator: "\n").first, line.hasPrefix("gitdir:")
    else { return nil }
    let path = line.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces)
    return path.hasPrefix("/") ? URL(filePath: path) : dir.appending(path: path)
}

func branchName(head: String) -> String? {
    let text = head.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.hasPrefix("ref:") {
        let ref = text.dropFirst(4).trimmingCharacters(in: .whitespaces)
        let name = ref.hasPrefix("refs/heads/") ? String(ref.dropFirst("refs/heads/".count)) : ref
        return name.isEmpty ? nil : name
    }
    // Detached HEAD: a commit hash.
    guard text.count >= 7, text.allSatisfy(\.isHexDigit) else { return nil }
    return String(text.prefix(7))
}
