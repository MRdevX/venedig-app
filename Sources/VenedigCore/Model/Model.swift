import Foundation

public struct RuleID: Hashable, Sendable, Codable, RawRepresentable, CustomStringConvertible, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }
    public var description: String { rawValue }
}

public enum JunkCategory: String, Sendable, Codable, CaseIterable, Identifiable {
    case developer
    case caches
    case unusedApps
    case downloads
    case appLeftovers
    case logsAndTemp

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .developer: "Developer"
        case .caches: "Caches"
        case .unusedApps: "Unused apps"
        case .downloads: "Downloads & installers"
        case .appLeftovers: "App leftovers"
        case .logsAndTemp: "Logs & temporary"
        }
    }

    public var summary: String {
        switch self {
        case .developer: "Build output, simulators and SDKs. Rebuilt or downloaded again when a tool needs them."
        case .caches: "Copies of things your apps can fetch again."
        case .unusedApps: "Apps not opened in months. Removing one takes its data with it."
        case .downloads: "Disk images already installed, and downloads untouched for a long time."
        case .appLeftovers: "Files left behind by apps that are gone or have updated."
        case .logsAndTemp: "Logs, crash reports and temporary files macOS has finished with."
        }
    }

    public var systemImage: String {
        switch self {
        case .developer: "hammer"
        case .caches: "shippingbox"
        case .unusedApps: "app.dashed"
        case .downloads: "arrow.down.circle"
        case .appLeftovers: "trash"
        case .logsAndTemp: "clock.arrow.circlepath"
        }
    }
}

public enum Risk: String, Sendable, Codable, Comparable {
    case safe
    case review
    case destructive

    private var order: Int {
        switch self { case .safe: 0; case .review: 1; case .destructive: 2 }
    }
    public static func < (lhs: Risk, rhs: Risk) -> Bool { lhs.order < rhs.order }
}

public enum CleanAction: Sendable, Hashable, Codable {
    case removePath
    case command([String])
}

public enum CleanMode: String, Sendable, Codable {
    case trash
    case permanent
}

public struct Finding: Sendable, Identifiable, Hashable, Codable {
    public let id: UUID
    public let ruleID: RuleID
    public let category: JunkCategory
    public let url: URL
    public let bytes: Int64
    public let itemCount: Int
    public let lastUsed: Date?
    public let name: String
    public let detail: String
    public let risk: Risk
    public let action: CleanAction
    public let selectedByDefault: Bool

    public init(
        id: UUID = UUID(),
        ruleID: RuleID,
        category: JunkCategory,
        url: URL,
        bytes: Int64,
        itemCount: Int,
        lastUsed: Date?,
        name: String,
        detail: String,
        risk: Risk,
        action: CleanAction = .removePath,
        selectedByDefault: Bool
    ) {
        self.id = id
        self.ruleID = ruleID
        self.category = category
        self.url = url
        self.bytes = bytes
        self.itemCount = itemCount
        self.lastUsed = lastUsed
        self.name = name
        self.detail = detail
        self.risk = risk
        self.action = action
        self.selectedByDefault = selectedByDefault
    }
}

public struct ScanReport: Sendable {
    public var findings: [Finding]
    public var errors: [RuleError]
    public var started: Date
    public var finished: Date

    public var totalBytes: Int64 { findings.reduce(0) { $0 + $1.bytes } }
    public var selectedBytes: Int64 { findings.filter(\.selectedByDefault).reduce(0) { $0 + $1.bytes } }
    public var duration: TimeInterval { finished.timeIntervalSince(started) }

    public func findings(in category: JunkCategory) -> [Finding] {
        findings.filter { $0.category == category }.sorted { $0.bytes > $1.bytes }
    }
}

public struct RuleError: Sendable, Error, CustomStringConvertible {
    public let ruleID: RuleID
    public let message: String
    public init(ruleID: RuleID, message: String) { self.ruleID = ruleID; self.message = message }
    public var description: String { "\(ruleID): \(message)" }
}

public enum ScanEvent: Sendable {
    case ruleStarted(RuleID)
    case finding(Finding)
    case ruleFinished(RuleID, findingCount: Int, bytes: Int64)
    case ruleFailed(RuleError)
    case finished(ScanReport)
}

public enum ByteFormat {
    nonisolated(unsafe) private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowsNonnumericFormatting = false
        return f
    }()
    public static func string(_ bytes: Int64) -> String { formatter.string(fromByteCount: bytes) }
}

public enum ByteParse {
    private static let units: [(String, Double)] = [("TB", 1e12), ("GB", 1e9), ("MB", 1e6), ("KB", 1e3), ("B", 1)]

    public static func bytes(_ text: String) -> Int64? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).uppercased()
        guard let unit = units.first(where: { trimmed.hasSuffix($0.0) }) else { return nil }
        let number = trimmed.dropLast(unit.0.count).trimmingCharacters(in: .whitespaces)
        guard let value = Double(number) else { return nil }
        return Int64((value * unit.1).rounded())
    }
}
