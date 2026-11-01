import Foundation
import VenedigModel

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

public enum ScanEvent: Sendable {
    case ruleStarted(RuleID)
    case finding(Finding)
    case ruleFinished(RuleID, findingCount: Int, bytes: Int64)
    case ruleFailed(RuleError)
    case finished(ScanReport)
}
