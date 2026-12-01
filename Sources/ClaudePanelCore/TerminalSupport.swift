import Foundation

/// Terminals inside the panel's own window.
@MainActor
public protocol TerminalHosting: AnyObject {
    var selectedTTY: String? { get }
    func open(path: String)
    func resume(sessionId: String, path: String)
    func showTerminal(inFolder path: String) -> Bool
    func showTerminal(tty: String) -> Bool
}

/// The panel may have been started from a Claude session, so its own variables must not reach the shells.
public func shellEnvironment(from source: [String: String]) -> [String: String] {
    let kept = ["HOME", "USER", "LOGNAME", "SHELL", "TMPDIR", "SSH_AUTH_SOCK"]
    var env = source.filter { kept.contains($0.key) }
    env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
    env["LANG"] = source["LANG"] ?? "en_US.UTF-8"
    env["TERM"] = "xterm-256color"
    env["COLORTERM"] = "truecolor"
    env["TERM_PROGRAM"] = "ClaudePanel"
    return env
}

public struct RGB: Sendable, Equatable {
    public let red, green, blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init?(_ text: String) {
        let hex = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard hex.wholeMatch(of: /[0-9a-fA-F]{6}/) != nil, let value = UInt32(hex, radix: 16) else { return nil }
        self.init(red: UInt8(value >> 16), green: UInt8(value >> 8 & 0xFF), blue: UInt8(value & 0xFF))
    }
}

public struct TerminalColors: Sendable, Equatable {
    public var background: RGB?
    public var foreground: RGB?
    public var palette: [Int: RGB] = [:]

    public init() {}

    mutating func apply(_ lines: [(key: String, value: String)]) {
        for (key, value) in lines {
            switch key {
            case "background": background = RGB(value) ?? background
            case "foreground": foreground = RGB(value) ?? foreground
            case "palette":
                let parts = value.split(separator: "=", maxSplits: 1).map(String.init)
                if parts.count == 2, let index = Int(parts[0]), (0..<16).contains(index), let color = RGB(parts[1]) {
                    palette[index] = color
                }
            default: break
            }
        }
    }
}

/// Font and colors from the owner's Ghostty config.
public struct GhosttyLook: Sendable, Equatable {
    public var fontFamily: String?
    public var fontSize: Double?
    public var dark = TerminalColors()
    public var light = TerminalColors()
    public var opacity: Double = 1
    public var copyOnSelect = false

    public init() {}

    public static func load(config: URL, themes: URL) -> GhosttyLook {
        let lines = entries(config)
        var look = GhosttyLook()
        let names = themeNames(lines.last { $0.key == "theme" }?.value ?? "")
        func theme(_ name: String) -> [(key: String, value: String)] {
            name.isEmpty || name.contains("/") ? [] : entries(themes.appending(path: name))
        }
        look.apply(lines)
        look.dark.apply(theme(names.dark))
        look.dark.apply(lines)
        // The colors in the config itself are picked for the dark theme.
        look.light.apply(theme(names.light))
        if look.light.background == nil { look.light = look.dark }
        return look
    }

    /// `Name` or `light:Name,dark:Name`.
    private static func themeNames(_ value: String) -> (dark: String, light: String) {
        var names = (dark: value, light: "Monokai Pro Light")
        for part in value.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if part.hasPrefix("dark:") { names.dark = part.dropFirst(5).trimmingCharacters(in: .whitespaces) }
            if part.hasPrefix("light:") { names.light = part.dropFirst(6).trimmingCharacters(in: .whitespaces) }
        }
        return names
    }

    private mutating func apply(_ lines: [(key: String, value: String)]) {
        for (key, value) in lines {
            switch key {
            case "font-family": fontFamily = value
            case "font-size": fontSize = Double(value) ?? fontSize
            case "background-opacity": opacity = Double(value).flatMap { (0...1).contains($0) ? $0 : nil } ?? opacity
            case "copy-on-select": copyOnSelect = value != "false"
            default: break
            }
        }
    }

    private static func entries(_ file: URL) -> [(key: String, value: String)] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, !parts[0].hasPrefix("#") else { return nil }
            return (parts[0], parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"")))
        }
    }
}
