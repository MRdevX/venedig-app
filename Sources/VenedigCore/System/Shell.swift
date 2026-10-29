import Foundation

public struct CommandResult: Sendable {
    public let status: Int32
    public let stdout: Data
    public let stderr: Data
    public var ok: Bool { status == 0 }
    public var output: String { String(decoding: stdout, as: UTF8.self) }
    public var errorOutput: String { String(decoding: stderr, as: UTF8.self) }
}

public struct CommandError: Error, CustomStringConvertible {
    public let command: [String]
    public let result: CommandResult
    public var description: String {
        "`\(command.joined(separator: " "))` exited \(result.status): \(result.errorOutput.trimmingCharacters(in: .whitespacesAndNewlines))"
    }
}

public struct Shell: Sendable {
    public init() {}

    public func run(_ argv: [String], cwd: URL? = nil, timeout: TimeInterval = 120) async throws -> CommandResult {
        precondition(!argv.isEmpty)
        let process = Process()
        if argv[0].contains("/") {
            process.executableURL = URL(fileURLWithPath: argv[0])
            process.arguments = Array(argv.dropFirst())
        } else {
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = argv
        }
        process.currentDirectoryURL = cwd
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice

        return try await withCheckedThrowingContinuation { cont in
            let box = ResultBox()
            process.terminationHandler = { p in
                let o = out.fileHandleForReading.readDataToEndOfFile()
                let e = err.fileHandleForReading.readDataToEndOfFile()
                box.resume(cont, .success(CommandResult(status: p.terminationStatus, stdout: o, stderr: e)))
            }
            do {
                try process.run()
            } catch {
                box.resume(cont, .failure(error))
                return
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if process.isRunning { process.terminate() }
            }
        }
    }

    @discardableResult
    public func check(_ argv: [String], cwd: URL? = nil, timeout: TimeInterval = 120) async throws -> CommandResult {
        let r = try await run(argv, cwd: cwd, timeout: timeout)
        guard r.ok else { throw CommandError(command: argv, result: r) }
        return r
    }

    public func json<T: Decodable>(_ type: T.Type, _ argv: [String], timeout: TimeInterval = 120) async throws -> T {
        let r = try await check(argv, timeout: timeout)
        return try JSONDecoder().decode(T.self, from: r.stdout)
    }

    private final class ResultBox: @unchecked Sendable {
        private let lock = NSLock()
        private var done = false
        func resume(_ cont: CheckedContinuation<CommandResult, any Error>, _ result: Result<CommandResult, any Error>) {
            lock.lock(); defer { lock.unlock() }
            guard !done else { return }
            done = true
            cont.resume(with: result)
        }
    }
}
