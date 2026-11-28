import Darwin
import Foundation
import VenedigModel

public struct CleanItemResult: Sendable {
    public enum Outcome: Sendable, Equatable {
        case trashed(to: URL)
        case deleted
        case commandRan
        case skipped(reason: String)
        case failed(String)
        case notStarted
        case dryRun
    }
    public let finding: Finding
    public let outcome: Outcome
    public var freedBytes: Int64 {
        switch outcome {
        case .trashed, .deleted, .commandRan: finding.bytes
        default: 0
        }
    }
}

public struct CleanReport: Sendable {
    public var items: [CleanItemResult]
    public var freeBefore: Int64
    public var freeAfter: Int64
    public var undoLog: URL?
    public var freedBytes: Int64 { items.reduce(0) { $0 + $1.freedBytes } }
    public var trashedBytes: Int64 { items.filter { if case .trashed = $0.outcome { true } else { false } }.reduce(0) { $0 + $1.finding.bytes } }
    public var skipped: [CleanItemResult] { items.filter { if case .skipped = $0.outcome { true } else { false } } }
    public var failed: [CleanItemResult] { items.filter { if case .failed = $0.outcome { true } else { false } } }
    public var notStarted: [CleanItemResult] { items.filter { $0.outcome == .notStarted } }
    public var attempted: [CleanItemResult] { items.filter { $0.outcome != .notStarted } }
    public var removed: [CleanItemResult] {
        items.filter { switch $0.outcome { case .trashed, .deleted, .commandRan: true; default: false } }
    }
    public var wasStopped: Bool { !notStarted.isEmpty }
}

public enum CleanEvent: Sendable {
    case starting(Finding)
    case finished(CleanItemResult)
}

public actor Cleaner {
    public let context: CleanContext
    private let rules: [RuleID: any CleanupRule]

    public init(rules: [any CleanupRule] = RuleCatalog.all, context: CleanContext) {
        self.context = context
        self.rules = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, $0) })
    }

    public func clean(_ findings: [Finding], mode: CleanMode, progress: (@Sendable (CleanEvent) async -> Void)? = nil) async -> CleanReport {
        let before = (try? VolumeInfo.current(for: context.paths.home).availableBytes) ?? 0
        let log = context.dryRun ? nil : UndoLog.open(paths: context.paths)
        var results: [CleanItemResult] = []
        var byRule: [RuleID: [Finding]] = [:]

        for f in findings {
            if Task.isCancelled {
                results.append(CleanItemResult(finding: f, outcome: .notStarted))
                continue
            }
            await progress?(.starting(f))
            let r = await cleanOne(f, mode: mode, log: log)
            await progress?(.finished(r))
            results.append(r)
            if r.freedBytes > 0 || context.dryRun { byRule[f.ruleID, default: []].append(f) }
        }
        for (ruleID, cleaned) in byRule {
            await rules[ruleID]?.didClean(cleaned, context)
        }
        log?.close()
        let after = (try? VolumeInfo.current(for: context.paths.home).availableBytes) ?? before
        return CleanReport(items: results, freeBefore: before, freeAfter: after, undoLog: log?.url)
    }

    private func cleanOne(_ f: Finding, mode: CleanMode, log: UndoLog?) async -> CleanItemResult {
        if let rule = rules[f.ruleID], let reason = await rule.preflight(f, context) {
            return CleanItemResult(finding: f, outcome: .skipped(reason: reason))
        }
        if let reason = PathPolicy.refusal(for: f.url, home: context.paths.home) {
            return CleanItemResult(finding: f, outcome: .skipped(reason: reason))
        }
        if context.dryRun { return CleanItemResult(finding: f, outcome: .dryRun) }

        switch f.action {
        case .command(let argv):
            do {
                try await context.shell.check(argv, timeout: 600)
                return CleanItemResult(finding: f, outcome: .commandRan)
            } catch {
                return CleanItemResult(finding: f, outcome: .failed(String(describing: error)))
            }
        case .removePath:
            guard FileManager.default.fileExists(atPath: f.url.path) else {
                return CleanItemResult(finding: f, outcome: .skipped(reason: "Already gone"))
            }
            switch mode {
            case .trash:
                do {
                    var trashed: NSURL?
                    try FileManager.default.trashItem(at: f.url, resultingItemURL: &trashed)
                    let dest = (trashed as URL?) ?? f.url
                    log?.record(original: f.url, trashed: dest, finding: f)
                    return CleanItemResult(finding: f, outcome: .trashed(to: dest))
                } catch {
                    return CleanItemResult(finding: f, outcome: .failed(error.localizedDescription))
                }
            case .permanent:
                let rc = removefile(f.url.path, nil, removefile_flags_t(REMOVEFILE_RECURSIVE))
                if rc == 0 {
                    log?.record(original: f.url, trashed: nil, finding: f)
                    return CleanItemResult(finding: f, outcome: .deleted)
                }
                return CleanItemResult(finding: f, outcome: .failed(String(cString: strerror(errno))))
            }
        }
    }
}

public enum PathPolicy {
    static let forbiddenPrefixes = ["/System", "/usr", "/bin", "/sbin", "/etc", "/Applications", "/Library/Apple", "/private/etc", "/dev"]

    public static func refusal(for url: URL, home: URL) -> String? {
        let p = url.standardizedFileURL.path
        if p == "/" || p == home.path { return "Refusing to remove a root directory" }
        for f in forbiddenPrefixes where p == f || p.hasPrefix(f + "/") { return "Refusing to touch \(f)" }
        let allowedRoots = [home.path, "/private/var/folders", "/var/folders", "/Library/Developer", "/private/tmp", "/tmp", "/opt/homebrew"]
        guard allowedRoots.contains(where: { p == $0 || p.hasPrefix($0 + "/") }) else {
            return "Path is outside the locations this app manages"
        }
        if isTopLevelHomeFolder(url, home: home) {
            return "Refusing to remove a top-level home folder"
        }
        return nil
    }

    private static func isTopLevelHomeFolder(_ url: URL, home: URL) -> Bool {
        let homeDepth = home.standardizedFileURL.pathComponents.count
        return url.standardizedFileURL.path.hasPrefix(home.path)
            && url.standardizedFileURL.pathComponents.count <= homeDepth + 1
    }
}

final class UndoLog: @unchecked Sendable {
    struct Entry: Codable {
        let date: Date
        let original: String
        let trashed: String?
        let bytes: Int64
        let rule: String
        let name: String
    }

    let url: URL
    private let handle: FileHandle
    private let lock = NSLock()
    private let encoder = JSONEncoder()

    static func directory(paths: Paths) -> URL {
        paths.applicationSupport.appending(path: "Venedig/undo", directoryHint: .isDirectory)
    }

    static func open(paths: Paths) -> UndoLog? {
        let dir = directory(paths: paths)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions.insert(.withFractionalSeconds)
        var url: URL
        var fd: Int32
        repeat {
            let stamp = formatter.string(from: Date()).replacingOccurrences(of: ":", with: "-")
            url = dir.appending(path: "clean-\(stamp).jsonl").standardizedFileURL
            fd = Darwin.open(url.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
        } while fd == -1 && errno == EEXIST
        guard fd >= 0 else { return nil }
        return UndoLog(url: url, handle: FileHandle(fileDescriptor: fd, closeOnDealloc: true))
    }

    private init(url: URL, handle: FileHandle) {
        self.url = url
        self.handle = handle
        encoder.dateEncodingStrategy = .iso8601
    }

    func record(original: URL, trashed: URL?, finding: Finding) {
        let e = Entry(date: Date(), original: original.path, trashed: trashed?.path, bytes: finding.bytes, rule: finding.ruleID.rawValue, name: finding.name)
        guard var data = try? encoder.encode(e) else { return }
        data.append(0x0A)
        lock.lock(); defer { lock.unlock() }
        try? handle.write(contentsOf: data)
    }

    func close() { try? handle.close() }

    static func entries(paths: Paths) -> [(log: URL, entry: Entry)] {
        let dir = directory(paths: paths)
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "jsonl" }.flatMap { file -> [(log: URL, entry: Entry)] in
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
            return text.split(separator: "\n").compactMap { try? decoder.decode(Entry.self, from: Data($0.utf8)) }.map { (log: file.standardizedFileURL, entry: $0) }
        }.sorted { $0.entry.date > $1.entry.date }
    }
}

public struct UndoEntry: Sendable, Identifiable {
    public var id: String { log.lastPathComponent + original.path + (trashed?.path ?? "") }
    public let log: URL
    public let date: Date
    public let original: URL
    public let trashed: URL?
    public let bytes: Int64
    public let name: String
    public var canRestore: Bool { trashed.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
}

public struct UndoSession: Sendable, Identifiable {
    public var id: URL { log }
    public let log: URL
    public let entries: [UndoEntry]
    public var date: Date { entries.map(\.date).max() ?? .distantPast }
    public var bytes: Int64 { entries.reduce(0) { $0 + $1.bytes } }
}

public enum Undo {
    public static func entries(paths: Paths = .current()) -> [UndoEntry] {
        UndoLog.entries(paths: paths).map {
            UndoEntry(log: $0.log, date: $0.entry.date, original: URL(fileURLWithPath: $0.entry.original), trashed: $0.entry.trashed.map { URL(fileURLWithPath: $0) }, bytes: $0.entry.bytes, name: $0.entry.name)
        }
    }

    public static func sessions(paths: Paths = .current()) -> [UndoSession] {
        Dictionary(grouping: entries(paths: paths), by: \.log)
            .map { UndoSession(log: $0.key, entries: $0.value) }
            .sorted { $0.log.lastPathComponent > $1.log.lastPathComponent }
    }

    public static func restore(_ entry: UndoEntry) throws {
        guard let trashed = entry.trashed else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: entry.original.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: trashed, to: entry.original)
    }
}
