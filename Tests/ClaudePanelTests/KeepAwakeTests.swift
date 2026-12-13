import Foundation
import IOKit.pwr_mgt
import Testing
@testable import ClaudePanel

@MainActor struct KeepAwakeTests {
    func ownAssertionNames() -> [String] {
        var byProcess: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&byProcess) == kIOReturnSuccess,
              let all = byProcess?.takeRetainedValue() as? [NSNumber: [[String: Any]]]
        else { return [] }
        return (all[NSNumber(value: getpid())] ?? []).compactMap { $0[kIOPMAssertionNameKey] as? String }
    }

    @Test func holdsAnIdleSleepAssertionOnlyWhileOn() {
        let name = "keep awake test \(UUID().uuidString)"
        let keepAwake = KeepAwake(name: name)
        #expect(!ownAssertionNames().contains(name))
        keepAwake.isOn = true
        #expect(ownAssertionNames().contains(name))
        keepAwake.isOn = false
        #expect(!ownAssertionNames().contains(name))
    }
}
