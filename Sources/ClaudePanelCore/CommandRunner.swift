import Foundation

public struct CommandResult: Sendable, Equatable {
    public let status: Int32
    public let out: String
    public let err: String

    public init(status: Int32, out: String, err: String) {
        self.status = status
        self.out = out
        self.err = err
    }
}

public protocol CommandRunning: Sendable {
    func run(_ executable: String, _ args: [String]) async throws -> CommandResult
}

public struct SystemCommandRunner: CommandRunning {
    public init() {}

    public func run(_ executable: String, _ args: [String]) async throws -> CommandResult {
        let process = Process()
        let out = Pipe(), err = Pipe()
        process.executableURL = URL(filePath: executable)
        process.arguments = args
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = out
        process.standardError = err
        try process.run()

        // Both pipes are drained at once: a full one would block the child.
        let outHandle = out.fileHandleForReading, errHandle = err.fileHandleForReading
        async let outData = Task.detached { try outHandle.readToEnd() ?? Data() }.value
        async let errData = Task.detached { try errHandle.readToEnd() ?? Data() }.value
        let (stdout, stderr) = try await (outData, errData)
        process.waitUntilExit()
        return CommandResult(
            status: process.terminationStatus,
            out: String(decoding: stdout, as: UTF8.self),
            err: String(decoding: stderr, as: UTF8.self)
        )
    }
}
