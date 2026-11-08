import Foundation
import VenedigModel

public protocol CleanupRule: Sendable {
    var id: RuleID { get }
    var name: String { get }
    var category: JunkCategory { get }
    var risk: Risk { get }
    var requiresFullDiskAccess: Bool { get }
    var explanation: String { get }

    func scan(_ ctx: ScanContext) async throws -> [Finding]

    func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String?

    func didClean(_ findings: [Finding], _ ctx: CleanContext) async
}

public extension CleanupRule {
    var requiresFullDiskAccess: Bool { false }
    func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? { nil }
    func didClean(_ findings: [Finding], _ ctx: CleanContext) async {}
}

public struct Paths: Sendable {
    public let home: URL
    public let tmpDir: URL
    public let systemTmp: URL
    public let projectRoots: [URL]
    public let applicationFolders: [URL]

    public init(
        home: URL,
        tmpDir: URL,
        projectRoots: [URL],
        systemTmp: URL = URL(fileURLWithPath: "/private/tmp", isDirectory: true),
        applicationFolders: [URL]? = nil
    ) {
        self.home = home
        self.tmpDir = tmpDir
        self.systemTmp = systemTmp
        self.projectRoots = projectRoots
        self.applicationFolders = applicationFolders ?? [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            home.appending(path: "Applications", directoryHint: .isDirectory),
        ]
    }

    public static func current(projectRoots: [URL]? = nil) -> Paths {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return Paths(
            home: home,
            tmpDir: tmp,
            projectRoots: projectRoots ?? [home.appending(path: "Develop", directoryHint: .isDirectory)]
        )
    }

    public var library: URL { home.appending(path: "Library", directoryHint: .isDirectory) }
    public var caches: URL { library.appending(path: "Caches", directoryHint: .isDirectory) }
    public var logs: URL { library.appending(path: "Logs", directoryHint: .isDirectory) }
    public var applicationSupport: URL { library.appending(path: "Application Support", directoryHint: .isDirectory) }
    public var developer: URL { library.appending(path: "Developer", directoryHint: .isDirectory) }
    public var xcode: URL { developer.appending(path: "Xcode", directoryHint: .isDirectory) }
    public var coreSimulator: URL { developer.appending(path: "CoreSimulator", directoryHint: .isDirectory) }
    public var androidSDK: URL { library.appending(path: "Android/sdk", directoryHint: .isDirectory) }
    public var androidHome: URL { home.appending(path: ".android", directoryHint: .isDirectory) }
    public var gradle: URL { home.appending(path: ".gradle", directoryHint: .isDirectory) }
    public var downloads: URL { home.appending(path: "Downloads", directoryHint: .isDirectory) }
    // `$TMPDIR` is `.../T/`; its siblings `C` (caches) and `X` (code-sign clones) live next to it.
    public var tmpSibling: (String) -> URL {
        { name in tmpDir.deletingLastPathComponent().appending(path: name, directoryHint: .isDirectory) }
    }
}

public struct ScanContext: Sendable {
    public let paths: Paths
    public let walker: DirectoryWalker
    public let shell: Shell
    public let processes: ProcessList
    public let now: Date

    public init(paths: Paths = .current(), walker: DirectoryWalker = DirectoryWalker(), shell: Shell = Shell(), processes: ProcessList = ProcessList(), now: Date = Date()) {
        self.paths = paths
        self.walker = walker
        self.shell = shell
        self.processes = processes
        self.now = now
    }

    public var fileManager: FileManager { FileManager.default }

    public func exists(_ url: URL) -> Bool { fileManager.fileExists(atPath: url.path) }

    public func children(of url: URL, directoriesOnly: Bool = false) -> [URL] {
        guard let items = try? fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: []) else { return [] }
        if !directoriesOnly { return items.sorted { $0.lastPathComponent < $1.lastPathComponent } }
        return items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    public func modificationDate(_ url: URL) -> Date? {
        try? fileManager.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
    }

    public func lastTouched(_ url: URL) -> Date? {
        let added = try? url.resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate
        return [modificationDate(url), added].compactMap { $0 }.max()
    }

    public func days(since date: Date?) -> Int? {
        guard let date else { return nil }
        return Int(now.timeIntervalSince(date) / 86_400)
    }

    public struct Classification: Sendable {
        public let detail: String
        public let risk: Risk?
        public let selectedByDefault: Bool
        public init(detail: String, risk: Risk? = nil, selectedByDefault: Bool) {
            self.detail = detail
            self.risk = risk
            self.selectedByDefault = selectedByDefault
        }
    }

    public func measure(
        _ url: URL,
        rule: any CleanupRule,
        name: String? = nil,
        detail: String,
        risk: Risk? = nil,
        lastUsed: Date? = nil,
        selectedByDefault: Bool,
        includeEmpty: Bool = false
    ) async throws -> Finding? {
        try await measure(url, rule: rule, name: name, lastUsed: lastUsed, includeEmpty: includeEmpty) { _ in
            Classification(detail: detail, risk: risk, selectedByDefault: selectedByDefault)
        }
    }

    public func measure(
        _ url: URL,
        rule: any CleanupRule,
        name: String? = nil,
        lastUsed: Date? = nil,
        includeEmpty: Bool = false,
        classify: (DirectorySize) -> Classification
    ) async throws -> Finding? {
        guard exists(url) else { return nil }
        let size = try await walker.size(of: url)
        guard includeEmpty || size.bytes > 0 else { return nil }
        let c = classify(size)
        return Finding(
            ruleID: rule.id,
            category: rule.category,
            url: url,
            bytes: size.bytes,
            itemCount: size.fileCount,
            lastUsed: lastUsed ?? size.newestModification ?? modificationDate(url),
            name: name ?? url.lastPathComponent,
            detail: c.detail,
            risk: c.risk ?? rule.risk,
            action: .removePath,
            selectedByDefault: c.selectedByDefault
        )
    }
}

public struct CleanContext: Sendable {
    public let paths: Paths
    public let shell: Shell
    public let processes: ProcessList
    public let dryRun: Bool

    public init(paths: Paths = .current(), shell: Shell = Shell(), processes: ProcessList = ProcessList(), dryRun: Bool) {
        self.paths = paths
        self.shell = shell
        self.processes = processes
        self.dryRun = dryRun
    }
}
