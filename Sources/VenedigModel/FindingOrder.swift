import Foundation

public struct FindingOrder: SortComparator, Hashable, Sendable {
    public enum Key: String, CaseIterable, Sendable, Identifiable {
        case size
        case name
        case lastUsed
        case risk

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .size: "Size"
            case .name: "Name"
            case .lastUsed: "Last used"
            case .risk: "Verdict"
            }
        }

        public var defaultOrder: SortOrder {
            switch self {
            case .size: .reverse
            case .name, .lastUsed, .risk: .forward
            }
        }
    }

    public var key: Key
    public var order: SortOrder

    public init(_ key: Key, order: SortOrder? = nil) {
        self.key = key
        self.order = order ?? key.defaultOrder
    }

    public static let largestFirst = FindingOrder(.size)

    public func compare(_ lhs: Finding, _ rhs: Finding) -> ComparisonResult {
        if key == .lastUsed, (lhs.lastUsed == nil) != (rhs.lastUsed == nil) {
            return lhs.lastUsed == nil ? .orderedDescending : .orderedAscending
        }
        let primary = Self.compare(lhs, rhs, by: key)
        guard primary == .orderedSame else { return order == .forward ? primary : primary.reversed }
        let bySize = Self.compare(rhs, lhs, by: .size)
        return bySize == .orderedSame ? Self.compare(lhs, rhs, by: .name) : bySize
    }

    private static func compare(_ lhs: Finding, _ rhs: Finding, by key: Key) -> ComparisonResult {
        switch key {
        case .size: ordered(lhs.bytes, rhs.bytes)
        case .name: lhs.name.localizedStandardCompare(rhs.name)
        case .lastUsed: ordered(lhs.lastUsed ?? .distantPast, rhs.lastUsed ?? .distantPast)
        case .risk: ordered(lhs.risk, rhs.risk)
        }
    }

    private static func ordered<T: Comparable>(_ lhs: T, _ rhs: T) -> ComparisonResult {
        lhs < rhs ? .orderedAscending : lhs > rhs ? .orderedDescending : .orderedSame
    }
}

private extension ComparisonResult {
    var reversed: ComparisonResult {
        switch self {
        case .orderedAscending: .orderedDescending
        case .orderedDescending: .orderedAscending
        case .orderedSame: .orderedSame
        }
    }
}
