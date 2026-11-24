import Darwin
import Foundation

public struct ProcessFacts: Sendable {
    public let startedAt: Date
    public let tty: String?

    public init(startedAt: Date, tty: String?) {
        self.startedAt = startedAt
        self.tty = tty
    }
}

public protocol ProcessReading: Sendable {
    func facts(pid: Int32) -> ProcessFacts?
}

public struct SystemProcessReader: ProcessReading {
    public init() {}

    public func facts(pid: Int32) -> ProcessFacts? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }

        let started = info.kp_proc.p_un.__p_starttime
        let seconds = Double(started.tv_sec) + Double(started.tv_usec) / 1_000_000
        return ProcessFacts(startedAt: Date(timeIntervalSince1970: seconds), tty: ttyPath(info.kp_eproc.e_tdev))
    }

    private func ttyPath(_ device: dev_t) -> String? {
        guard device != -1 else { return nil }
        var buffer = [CChar](repeating: 0, count: 64)
        guard devname_r(device, S_IFCHR, &buffer, Int32(buffer.count)) != nil else { return nil }
        let name = String(decoding: buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
        return "/dev/" + name
    }
}
