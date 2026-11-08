import Foundation
import VenedigModel

public struct OldDownloadsRule: CleanupRule {
    public let id: RuleID = "old-downloads"
    public let name = "Old downloads"
    public let category = JunkCategory.downloads
    public let risk = Risk.review
    public let explanation = "Files and folders in ~/Downloads nobody has changed for three months. Listed for review only, since a download can be the only copy of something. Installers are listed by their own rule."

    public init() {}

    static let staleAfterDays = 90

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let apps = DownloadsInstallersRule.installedApps(ctx)
        var out: [Finding] = []
        for item in ctx.children(of: ctx.paths.downloads) where !item.lastPathComponent.hasPrefix(".") && !DownloadsInstallersRule.lists(item, apps: apps) {
            let touched = ctx.lastTouched(item)
            guard let days = ctx.days(since: touched), days >= Self.staleAfterDays else { continue }
            if let f = try await ctx.measure(item, rule: self, detail: "Untouched for \(days) days", lastUsed: touched, selectedByDefault: false) { out.append(f) }
        }
        return out
    }
}
