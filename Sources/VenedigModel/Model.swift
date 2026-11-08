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
    case applications
    case downloads
    case largeFiles
    case appLeftovers
    case logsAndTemp

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .developer: "Developer"
        case .caches: "Caches"
        case .applications: "Applications"
        case .downloads: "Downloads & installers"
        case .largeFiles: "Large & old files"
        case .appLeftovers: "App leftovers"
        case .logsAndTemp: "Logs & temporary"
        }
    }

    public var summary: String {
        switch self {
        case .developer: "Build output, simulators and SDKs. Rebuilt or downloaded again when a tool needs them."
        case .caches: "Copies of things your apps can fetch again."
        case .applications: "Apps on this Mac, the ones not opened in months first. Removing one takes its data with it."
        case .downloads: "Disk images already installed, and downloads untouched for a long time."
        case .largeFiles: "Big files of your own that nobody has opened in months. Only you can say if they can go."
        case .appLeftovers: "Files left behind by apps that are gone or have updated."
        case .logsAndTemp: "Logs, crash reports and temporary files macOS has finished with."
        }
    }

    public var systemImage: String {
        switch self {
        case .developer: "hammer"
        case .caches: "shippingbox"
        case .applications: "app.dashed"
        case .downloads: "arrow.down.circle"
        case .largeFiles: "doc.badge.clock"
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

public struct RuleError: Sendable, Error, CustomStringConvertible {
    public let ruleID: RuleID
    public let message: String
    public init(ruleID: RuleID, message: String) { self.ruleID = ruleID; self.message = message }
    public var description: String { "\(ruleID): \(message)" }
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
