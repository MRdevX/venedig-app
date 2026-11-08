import Foundation
import VenedigModel

public struct UserLogsRule: CleanupRule {
    public let id: RuleID = "user-logs"
    public let name = "App logs"
    public let category = JunkCategory.logsAndTemp
    public let risk = Risk.safe
    public let explanation = "Log files apps write to ~/Library/Logs. Apps start new ones when they need to. Logs untouched for a week are preselected; crash reports and IDE logs are listed by their own rules."

    public init() {}

    static let staleAfterDays = 7
    static let claimed: Set<String> = JetBrainsCachesRule.vendorFolders.union([DiagnosticReportsRule.folder])

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for item in ctx.children(of: ctx.paths.logs) where !Self.claimed.contains(item.lastPathComponent) && !item.lastPathComponent.hasPrefix(".") {
            let f = try await ctx.measure(item, rule: self) { size in
                let days = ctx.days(since: size.newestModification) ?? 0
                let stale = days >= Self.staleAfterDays
                return .init(detail: stale ? "Not written for \(days) days" : "Written in the last week", selectedByDefault: stale)
            }
            if let f { out.append(f) }
        }
        return out
    }
}
