import Foundation
import Testing
@testable import ClaudePanelCore

@Suite struct UsageTests {
    /// 2026-11-25 08:16:00 UTC
    let now = Date(timeIntervalSince1970: 1_795_594_560)

    /// One account in the shape cswap 1.2.0 prints.
    func usage(_ fields: String) async throws -> AccountUsage? {
        let json = """
        {"schemaVersion":1,"activeAccountNumber":1,"accounts":[{"number":1,"email":"user@example.com",
        "organizationName":"Org","organizationUuid":"u1","isOrganization":true,"active":true,\(fields)}]}
        """
        let runner = FakeRunner(CommandResult(status: 0, out: json, err: ""))
        let refs = try await CswapAccounts(home: URL(filePath: "/Users/x"), runner: runner).refs()
        return try #require(refs.first).usage
    }

    @Test func readsWindowsAndModelLimits() async throws {
        let read = try await usage("""
        "usageStatus":"ok","usage":{
        "fiveHour":{"pct":2.0,"resetsAt":"2026-11-25T11:49:59.539291+00:00","countdown":"3h 33m","clock":"13:49"},
        "sevenDay":{"pct":49.0,"resetsAt":"2026-11-26T22:00:00+00:00","expectedPct":77.5,"aheadOfPace":false},
        "scoped":[{"pct":7.0,"resetsAt":"2026-11-26T22:00:00Z","name":"Fable"}]},
        "usageFetchedAt":"2026-11-25T08:15:10Z","usageAgeSeconds":74.8
        """)
        let result = try #require(read)
        #expect(result.windows.map(\.name) == ["5h", "7d"])
        #expect(result.windows.map(\.percent) == [2, 49])
        #expect(result.windows[0].resetsAt == Date(timeIntervalSince1970: 1_795_607_399))
        #expect(result.windows[1].resetsAt == Date(timeIntervalSince1970: 1_795_730_400))
        #expect(result.models.map(\.name) == ["Fable"])
        #expect(result.models[0].resetsAt == Date(timeIntervalSince1970: 1_795_730_400))
        #expect(result.measuredAt == Date(timeIntervalSince1970: 1_795_594_510))
        #expect(result.isCurrent)
    }

    @Test func oldMeasurementIsUsedWhenThereIsNoCurrentOne() async throws {
        let read = try await usage("""
        "usageStatus":"unavailable","usage":null,"usageError":"http-429",
        "lastGoodUsage":{"fiveHour":{"pct":16.0}},"lastGoodFetchedAt":"2026-11-25T08:15:10Z","lastGoodAgeSeconds":7200.0
        """)
        let result = try #require(read)
        #expect(result.windows.map(\.percent) == [16])
        #expect(result.measuredAt == Date(timeIntervalSince1970: 1_795_594_510))
        #expect(result.isCurrent == false)
    }

    @Test func noMeasurementIsNotZero() async throws {
        #expect(try await usage(#""usageStatus":"api_key","usage":null"#) == nil)
        #expect(try await usage(#""usageStatus":"ok","usage":{}"#) == nil)
    }

    @Test func unknownUsageShapeDoesNotBreakTheAccountList() async throws {
        #expect(try await usage(#""usage":"later""#) == nil)
        let partial = try await usage(#""usage":{"fiveHour":{"pct":"many"},"sevenDay":{"pct":49.0},"scoped":[{"pct":1.0},{"pct":7.0,"name":"Fable"}]}"#)
        #expect(partial?.windows.map(\.name) == ["7d"])
        #expect(partial?.models.map(\.name) == ["Fable"])
    }

    @Test func percentIsUnknownAfterTheReset() {
        let window = UsageWindow(name: "5h", percent: 97, resetsAt: now)
        #expect(window.percent(at: now.addingTimeInterval(-1)) == 97)
        #expect(window.percent(at: now) == nil)
        #expect(window.level(at: now.addingTimeInterval(-1)) == .critical)
        #expect(window.level(at: now) == .normal)
        #expect(UsageWindow(name: "5h", percent: 40, resetsAt: nil).percent(at: now) == 40)
    }

    @Test(arguments: [(79.9, UsageLevel.normal), (80, .high), (94.9, .high), (95, .critical), (100, .critical)])
    func levelFollowsThePercent(percent: Double, level: UsageLevel) {
        #expect(UsageWindow(name: "5h", percent: percent, resetsAt: nil).level(at: now) == level)
    }

    @Test(arguments: [
        (30.0, "<1m"), (720, "12m"), (3600, "1h 0m"), (12_780, "3h 33m"), (86_400, "1d 0h"), (133_200, "1d 13h"),
    ])
    func timeLeftUsesTheTwoLargestUnits(seconds: Double, text: String) {
        #expect(timeLeft(until: now.addingTimeInterval(seconds), now: now) == text)
    }
}
