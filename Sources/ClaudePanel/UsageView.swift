import ClaudePanelCore
import SwiftUI

struct UsageView: View {
    let usage: GroupUsage

    var body: some View {
        switch usage {
        case .hidden: EmptyView()
        case .unavailable: Text("usage unavailable").font(.caption).foregroundStyle(.tertiary)
        case .known(let usage):
            TimelineView(.everyMinute) { context in
                VStack(spacing: 2) {
                    ForEach(usage.windows, id: \.name) { row($0, now: context.date) }
                }
                .opacity(usage.isCurrent ? 1 : 0.5)
                .contentShape(.rect)
                .help(details(usage, now: context.date))
            }
        }
    }

    private func row(_ window: UsageWindow, now: Date) -> some View {
        let percent = window.percent(at: now)
        return HStack(spacing: 6) {
            Text(window.name).frame(width: 18, alignment: .leading)
            bar(percent ?? 0, color: color(window.level(at: now)))
            Text(percentText(percent)).frame(width: 34, alignment: .trailing)
            Text(resetText(window, now: now)).foregroundStyle(.tertiary).frame(width: 46, alignment: .trailing)
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    /// ProgressView loses its tint while the window is inactive, and the color is the warning.
    private func bar(_ percent: Double, color: Color) -> some View {
        GeometryReader { area in
            Capsule().fill(.quaternary)
            Capsule().fill(color).frame(width: area.size.width * min(max(percent, 0), 100) / 100)
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    private func color(_ level: UsageLevel) -> Color {
        switch level {
        case .normal: .accentColor
        case .high: .orange
        case .critical: .red
        }
    }

    private func percentText(_ percent: Double?) -> String {
        percent.map { "\(Int($0))%" } ?? "–"
    }

    private func resetText(_ window: UsageWindow, now: Date) -> String {
        guard let date = window.resetsAt, date > now else { return "" }
        return timeLeft(until: date, now: now)
    }

    private func details(_ usage: AccountUsage, now: Date) -> String {
        var lines = (usage.windows + usage.models).map { window in
            let percent = percentText(window.percent(at: now))
            guard let date = window.resetsAt, date > now else { return "\(window.name): \(percent)" }
            return "\(window.name): \(percent), resets \(date.formatted(date: .abbreviated, time: .shortened))"
        }
        if let date = usage.measuredAt {
            lines.append("Measured \(date.formatted(date: .abbreviated, time: .shortened))")
        }
        return lines.joined(separator: "\n")
    }
}
