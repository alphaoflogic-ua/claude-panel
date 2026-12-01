import Foundation

public enum UsageLevel: Sendable, Equatable {
    case normal, high, critical
}

public struct UsageWindow: Sendable, Equatable {
    public let name: String
    public let percent: Double
    public let resetsAt: Date?

    /// Nothing is known about a window that has reset since it was measured.
    public func percent(at now: Date) -> Double? {
        if let resetsAt, resetsAt <= now { return nil }
        return percent
    }

    public func level(at now: Date) -> UsageLevel {
        switch percent(at: now) ?? 0 {
        case 95...: .critical
        case 80...: .high
        default: .normal
        }
    }
}

public struct AccountUsage: Sendable, Equatable {
    public let windows: [UsageWindow]
    /// Separate weekly limits of single models.
    public let models: [UsageWindow]
    public let measuredAt: Date?
    /// False for the last known numbers, shown when cswap has no recent ones.
    public let isCurrent: Bool
}

public enum GroupUsage: Sendable, Equatable {
    case hidden, unavailable
    case known(AccountUsage)
}

public func timeLeft(until date: Date, now: Date) -> String {
    let minutes = Int(date.timeIntervalSince(now) / 60)
    let hours = minutes / 60
    if hours >= 24 { return "\(hours / 24)d \(hours % 24)h" }
    if hours > 0 { return "\(hours)h \(minutes % 60)m" }
    return minutes > 0 ? "\(minutes)m" : "<1m"
}

/// The usage fields of one account in `cswap list --json`.
struct CswapUsage: Decodable {
    private let usage: Lossy<Numbers>?
    private let usageFetchedAt: Lossy<String>?
    private let lastGoodUsage: Lossy<Numbers>?
    private let lastGoodFetchedAt: Lossy<String>?

    var account: AccountUsage? {
        usage?.value?.account(measured: usageFetchedAt?.value, isCurrent: true)
            ?? lastGoodUsage?.value?.account(measured: lastGoodFetchedAt?.value, isCurrent: false)
    }

    private struct Numbers: Decodable {
        let fiveHour: Lossy<Window>?
        let sevenDay: Lossy<Window>?
        let scoped: Lossy<[Lossy<Window>]>?

        func account(measured: String?, isCurrent: Bool) -> AccountUsage? {
            let windows = [fiveHour?.value?.named("5h"), sevenDay?.value?.named("7d")].compactMap(\.self)
            let models = (scoped?.value ?? []).compactMap { limit in
                limit.value.flatMap { window in window.name.map(window.named) }
            }
            guard !windows.isEmpty || !models.isEmpty else { return nil }
            return AccountUsage(windows: windows, models: models, measuredAt: measured.flatMap(cswapDate), isCurrent: isCurrent)
        }
    }

    private struct Window: Decodable {
        let pct: Double
        let resetsAt: String?
        let name: String?

        func named(_ name: String) -> UsageWindow {
            UsageWindow(name: name, percent: pct, resetsAt: resetsAt.flatMap(cswapDate))
        }
    }

    /// An unexpected shape must not break the account list.
    private struct Lossy<Value: Decodable>: Decodable {
        let value: Value?

        init(from decoder: Decoder) {
            value = try? Value(from: decoder)
        }
    }
}

private func cswapDate(_ text: String) -> Date? {
    try? Date(text.replacing(/\.\d+/, with: ""), strategy: .iso8601)
}
