import Foundation
import VenedigModel

public struct DiagnosticReportsRule: CleanupRule {
    public let id: RuleID = "diagnostic-reports"
    public let name = "Crash reports"
    public let category = JunkCategory.logsAndTemp
    public let risk = Risk.safe
    public let explanation = "Crash, hang and resource reports macOS keeps in ~/Library/Logs/DiagnosticReports. Only useful when you are reporting a crash; anything already sent to Apple or a developer can go."

    public init() {}

    static let folder = "DiagnosticReports"

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let url = ctx.paths.logs.appending(path: Self.folder, directoryHint: .isDirectory)
        return try await ctx.measure(url, rule: self, name: "Crash and diagnostic reports") { size in
            .init(detail: "\(size.fileCount) reports", selectedByDefault: true)
        }.map { [$0] } ?? []
    }
}
