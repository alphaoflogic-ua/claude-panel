import Foundation

public struct TranscriptInfo: Sendable, Equatable {
    public let title: String?
    public let lastPhrase: String?

    public init(title: String?, lastPhrase: String?) {
        self.title = title
        self.lastPhrase = lastPhrase
    }
}

public func displayName(session: Session, info: TranscriptInfo) -> String {
    if session.nameSource == "user", let name = session.name { return name }
    if let title = info.title { return title }
    // Until the first prompt Claude names a session after its folder plus a random suffix.
    if session.nameSource == "derived" { return URL(filePath: session.cwd).lastPathComponent }
    return session.name ?? "Session"
}

public actor TranscriptReader {
    private struct Cached {
        let size: UInt64
        let modified: Date
        let info: TranscriptInfo
    }

    private static let firstChunk: UInt64 = 256 * 1024
    private static let maxChunk: UInt64 = 4 * 1024 * 1024
    private static let phraseLimit = 160

    private let home: URL
    private var paths: [String: URL] = [:]
    private var cache: [URL: Cached] = [:]

    public init(home: URL) {
        self.home = home
    }

    public func info(sessionId: String, profile: ProfileRef) -> TranscriptInfo {
        let empty = TranscriptInfo(title: nil, lastPhrase: nil)
        guard let file = locate(sessionId: sessionId, profile: profile),
              let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              let size = attributes[.size] as? UInt64,
              let modified = attributes[.modificationDate] as? Date
        else { return empty }

        if let cached = cache[file], cached.size == size, cached.modified == modified { return cached.info }
        guard let info = try? Self.read(file, size: size) else { return empty }
        cache[file] = Cached(size: size, modified: modified, info: info)
        return info
    }

    private func locate(sessionId: String, profile: ProfileRef) -> URL? {
        if let known = paths[sessionId], FileManager.default.fileExists(atPath: known.path) { return known }
        var roots = [home.appending(path: ".claude")]
        if case .slot(let slot) = profile, let folder = profileFolder(slot: slot, home: home) { roots.append(folder) }

        for root in roots {
            let projects = root.appending(path: "projects")
            for name in (try? FileManager.default.contentsOfDirectory(atPath: projects.path)) ?? [] {
                let file = projects.appending(path: "\(name)/\(sessionId).jsonl")
                if FileManager.default.fileExists(atPath: file.path) {
                    paths[sessionId] = file
                    return file
                }
            }
        }
        return nil
    }

    private static func read(_ file: URL, size: UInt64) throws -> TranscriptInfo {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }

        var chunk = firstChunk
        while true {
            let offset = size > chunk ? size - chunk : 0
            try handle.seek(toOffset: offset)
            let data = try handle.readToEnd() ?? Data()
            let info = scan(data, startsMidLine: offset > 0)
            if offset == 0 || chunk >= maxChunk || (info.title != nil && info.lastPhrase != nil) { return info }
            chunk *= 2
        }
    }

    private static func scan(_ data: Data, startsMidLine: Bool) -> TranscriptInfo {
        var custom: String?, ai: String?, phrase: String?
        let decoder = JSONDecoder()
        for line in data.split(separator: UInt8(ascii: "\n")).dropFirst(startsMidLine ? 1 : 0).reversed() {
            guard let record = try? decoder.decode(Record.self, from: line) else { continue }
            switch record.type {
            case "custom-title": custom = custom ?? record.customTitle
            case "ai-title": ai = ai ?? record.aiTitle
            case "assistant" where record.isSidechain != true && phrase == nil:
                phrase = record.message?.content?.last { $0.type == "text" }?.text.flatMap(shorten)
            default: break
            }
        }
        return TranscriptInfo(title: custom ?? ai, lastPhrase: phrase)
    }

    private static func shorten(_ text: String) -> String? {
        let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return flat.isEmpty ? nil : String(flat.prefix(phraseLimit))
    }

    private struct Record: Decodable {
        let type: String
        let isSidechain: Bool?
        let customTitle: String?
        let aiTitle: String?
        let message: Message?
    }

    private struct Message: Decodable {
        let content: [Block]?

        // User records carry a plain string here; only block lists matter.
        init(from decoder: Decoder) throws {
            content = try? decoder.container(keyedBy: CodingKeys.self).decode([Block].self, forKey: .content)
        }

        enum CodingKeys: CodingKey { case content }
    }

    private struct Block: Decodable {
        let type: String
        let text: String?
    }
}
