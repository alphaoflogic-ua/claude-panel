import IOKit.pwr_mgt
import Observation

/// What `caffeinate -i` does: the Mac does not sleep while idle.
/// The system drops the assertion when the panel exits, even if it crashes.
@MainActor @Observable
final class KeepAwake {
    var isOn = false {
        didSet { isOn ? hold() : release() }
    }

    @ObservationIgnored private let name: String
    @ObservationIgnored private var assertion: IOPMAssertionID?

    init(name: String = "Claude Panel: caffeinate") {
        self.name = name
    }

    private func hold() {
        guard assertion == nil else { return }
        var id = IOPMAssertionID(0)
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertPreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            name as CFString,
            &id
        )
        if result == kIOReturnSuccess { assertion = id } else { isOn = false }
    }

    private func release() {
        guard let id = assertion else { return }
        IOPMAssertionRelease(id)
        assertion = nil
    }
}
