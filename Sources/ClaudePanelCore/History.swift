import Foundation

public struct HistoryItem: Sendable, Identifiable, Equatable {
    public let id: String
    public let title: String
    /// Where the dialog can be resumed; nil when the folder no longer exists.
    public let folder: String?
    public let recordedFolder: String
    public let modified: Date
    public let hasAnswer: Bool
    let file: URL

    public var canOpen: Bool { hasAnswer && folder != nil }
}

/// Saved dialogs, read from the transcripts Claude itself writes. The panel keeps no copy.
public actor HistoryReader {
    private struct Summary {
        let title: String?
        let prompt: String?
        let cwds: [String]
        let hasAnswer: Bool
    }

    private struct Cached {
        let size: Int
        let modified: Date
        let summary: Summary
    }

    private static let chunk = 256 * 1024
    private static let titleLimit = 120

    private let home: URL
    private var cache: [URL: Cached] = [:]

    public init(home: URL) {
        self.home = home
    }

    public func items(excluding running: Set<String>) -> [HistoryItem] {
        var seen: [URL: Cached] = [:]
        var result: [HistoryItem] = []
        for project in projectFolders() {
            let name = project.lastPathComponent
            var folders: [String]?
            for file in children(project) {
                let id = file.deletingPathExtension().lastPathComponent
                guard file.pathExtension == "jsonl", UUID(uuidString: id) != nil,
                      let entry = entry(file)
                else { continue }
                seen[file] = entry
                guard !running.contains(id) else { continue }

                let summary = entry.summary
                let recorded = summary.cwds.first { encoded($0) == name } ?? summary.cwds.first ?? name
                let candidates = folders ?? existingFolders(named: name)
                folders = candidates
                result.append(HistoryItem(
                    id: id, title: summary.hasAnswer ? summary.title ?? summary.prompt ?? "Untitled" : "Empty",
                    folder: candidates.contains(recorded) ? recorded : candidates.first, recordedFolder: recorded,
                    modified: entry.modified, hasAnswer: summary.hasAnswer, file: file
                ))
            }
        }
        cache = seen
        return result.sorted { $0.modified == $1.modified ? $0.id < $1.id : $0.modified > $1.modified }
    }

    // cswap links each profile's `projects` to the shared folder.
    private func projectFolders() -> [URL] {
        let roots = [home.appending(path: ".claude")] + profileFolders(home: home).map(\.url)
        var seen: Set<String> = []
        return roots
            .map { $0.appending(path: "projects").resolvingSymlinksInPath() }
            .filter { seen.insert($0.path).inserted }
            .flatMap(children)
    }

    private func entry(_ file: URL) -> Cached? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              let size = attributes[.size] as? Int, let modified = attributes[.modificationDate] as? Date
        else { return nil }
        if let cached = cache[file], cached.size == size, cached.modified == modified { return cached }
        guard let summary = try? Self.read(file, size: size) else { return nil }
        return Cached(size: size, modified: modified, summary: summary)
    }

    private static func read(_ file: URL, size: Int) throws -> Summary {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let head = records(try handle.read(upToCount: chunk) ?? Data(), startsMidLine: false)
        var tail = head
        if size > chunk {
            try handle.seek(toOffset: UInt64(size - chunk))
            tail = records(try handle.readToEnd() ?? Data(), startsMidLine: true)
        }
        return Summary(
            title: tail.lazy.compactMap(\.customTitle).last ?? tail.lazy.compactMap(\.aiTitle).last,
            prompt: head.lazy.compactMap(\.prompt).first,
            cwds: head.compactMap(\.cwd),
            hasAnswer: size > chunk || head.contains { $0.type == "assistant" }
        )
    }

    private static func records(_ data: Data, startsMidLine: Bool) -> [Record] {
        let decoder = JSONDecoder()
        return data.split(separator: UInt8(ascii: "\n")).dropFirst(startsMidLine ? 1 : 0)
            .compactMap { try? decoder.decode(Record.self, from: $0) }
    }

    private struct Record: Decodable {
        let type: String
        let cwd: String?
        let isMeta: Bool?
        let customTitle: String?
        let aiTitle: String?
        let message: Message?

        var prompt: String? {
            guard type == "user", isMeta != true, let text = message?.text, !text.hasPrefix("<") else { return nil }
            let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return flat.isEmpty ? nil : String(flat.prefix(titleLimit))
        }
    }

    private struct Message: Decodable {
        let text: String?

        // A prompt is a plain string, or a block list when something is attached.
        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            text = (try? values.decode(String.self, forKey: .content))
                ?? (try? values.decode([Block].self, forKey: .content))?.first { $0.type == "text" }?.text
        }

        enum CodingKeys: CodingKey { case content }
    }

    private struct Block: Decodable {
        let type: String
        let text: String?
    }
}

/// Moves the dialog and its own folder (subagents, tool results). The project's `memory` is not part of a dialog.
public func moveToTrash(_ item: HistoryItem, trash: (URL) throws -> Void) throws {
    try trash(item.file)
    let extras = item.file.deletingPathExtension()
    if FileManager.default.fileExists(atPath: extras.path) { try trash(extras) }
}

public func matching(_ items: [HistoryItem], query: String) -> [HistoryItem] {
    let query = query.trimmingCharacters(in: .whitespaces)
    guard !query.isEmpty else { return items }
    return items.filter {
        $0.title.localizedCaseInsensitiveContains(query)
            || ($0.folder ?? $0.recordedFolder).localizedCaseInsensitiveContains(query)
    }
}

/// Claude names a project's folder after its path, with a dash for everything but ASCII letters and digits.
private func encoded(_ path: String) -> String {
    String(path.utf16.map { unit in
        let scalar = Unicode.Scalar(unit)
        guard let scalar, scalar.isASCII, scalar.properties.isAlphabetic || ("0"..."9").contains(scalar) else { return "-" }
        return Character(scalar)
    })
}

/// The encoding is lossy, so the folder is found by walking the disk. This also finds a project that was moved along with its dialogs.
private func existingFolders(named name: String, under parent: URL = URL(filePath: "/")) -> [String] {
    guard !name.isEmpty else { return [parent.path] }
    return children(parent).flatMap { child -> [String] in
        let part = encoded("/" + child.lastPathComponent)
        guard name == part || name.hasPrefix(part + "-") else { return [] }
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: child.path, isDirectory: &isFolder), isFolder.boolValue else { return [] }
        return existingFolders(named: String(name.dropFirst(part.count)), under: child)
    }
}

private func children(_ folder: URL) -> [URL] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    return names.map { folder.appending(path: $0) }
}
