import Foundation

public enum BulkSelection: Sendable {
    case all
    case recommended
    case none
    case invert

    public struct Change: Sendable {
        public var tick: [Finding.ID] = []
        public var untick: [Finding.ID] = []
    }

    public func change(over findings: [Finding], selected: Set<Finding.ID>) -> Change {
        var change = Change()
        for f in findings {
            let isTicked = selected.contains(f.id)
            let wantTicked: Bool = switch self {
            case .all: isTicked || f.isBulkSelectable
            case .recommended: f.selectedByDefault
            case .none: false
            case .invert: !isTicked && f.isBulkSelectable
            }
            if wantTicked, !isTicked { change.tick.append(f.id) }
            if !wantTicked, isTicked { change.untick.append(f.id) }
        }
        return change
    }
}

public extension Finding {
    var isBulkSelectable: Bool { risk != .destructive }
}
