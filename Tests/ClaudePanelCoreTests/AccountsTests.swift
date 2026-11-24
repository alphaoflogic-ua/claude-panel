import Foundation
import Testing
@testable import ClaudePanelCore

actor FakeRunner: CommandRunning {
    var calls: [(executable: String, args: [String])] = []
    let result: CommandResult
    init(_ result: CommandResult) { self.result = result }
    func run(_ executable: String, _ args: [String]) async throws -> CommandResult {
        calls.append((executable, args))
        return result
    }
}

@Suite struct AccountsTests {
    let listJSON = """
    {"schemaVersion":1,"activeAccountNumber":1,"accounts":[
     {"number":1,"email":"user@example.com","organizationName":"Org","organizationUuid":"u1","active":true,"usage":{"x":1}},
     {"number":2,"email":"other@example.com","organizationName":null,"organizationUuid":null,"active":false}]}
    """

    func ref(_ number: Int, active: Bool = false, identity: String) -> AccountRef {
        AccountRef(number: number, active: active, identity: identity)
    }

    @Test func identityIsHashNotEmail() async throws {
        let runner = FakeRunner(CommandResult(status: 0, out: listJSON, err: ""))
        let source = CswapAccounts(home: URL(filePath: "/Users/x"), runner: runner)
        let refs = try await source.refs()
        #expect(refs.map(\.number) == [1, 2])
        #expect(refs.map(\.active) == [true, false])
        #expect(refs[0].identity.wholeMatch(of: /[0-9a-f]{64}/) != nil)
        #expect(refs[0].identity != refs[1].identity)
        #expect(await runner.calls.first?.executable == "/Users/x/.local/bin/cswap")
        #expect(await runner.calls.first?.args == ["list", "--json"])
        #expect(try await source.details().map(\.organizationName) == ["Org", nil])
    }

    @Test func failureDoesNotLeakOutput() async {
        let runner = FakeRunner(CommandResult(status: 1, out: "", err: "bad user@example.com"))
        let source = CswapAccounts(home: URL(filePath: "/Users/x"), runner: runner)
        await #expect(throws: AccountsError.listFailed) { try await source.refs() }
    }

    @Test func nameFollowsAccountAfterSlotSwap() {
        var config = PanelConfig()
        config.accountNames = ["aaa": "Home", "bbb": "Other"]
        let before = [ref(1, active: true, identity: "aaa"), ref(2, identity: "bbb")]
        let after = [ref(2, identity: "aaa"), ref(1, active: true, identity: "bbb")]
        #expect(accountName(profile: .slot(2), refs: before, config: config) == "Other")
        #expect(accountName(profile: .slot(2), refs: after, config: config) == "Home")
        #expect(accountName(profile: .defaultProfile, refs: after, config: config) == "Other")
    }

    @Test func unnamedIsNeutral() {
        let refs = [ref(1, active: true, identity: "aaa"), ref(2, identity: "bbb")]
        var config = PanelConfig()
        config.accountNames = ["bbb": "   "]
        #expect(accountName(profile: .slot(2), refs: refs, config: config) == "Account 2")
        #expect(accountName(profile: .defaultProfile, refs: refs, config: config) == "Account 1")
        #expect(accountName(profile: .defaultProfile, refs: [], config: config) == "Account")
        #expect(accountName(profile: .slot(3), refs: [], config: config) == "Account 3")
    }
}
