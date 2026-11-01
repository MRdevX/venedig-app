import Foundation
import VenedigModel

public struct XcodeArchivesRule: CleanupRule {
    public let id: RuleID = "xcode-archives"
    public let name = "Xcode Archives"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "Archives from Product > Archive. Needed to symbolicate crash logs of builds you shipped from this Mac. Old ones for versions no longer in the wild can go."
    public var staleAfterDays = 90

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let root = ctx.paths.xcode.appending(path: "Archives", directoryHint: .isDirectory)
        var out: [Finding] = []
        for day in ctx.children(of: root, directoriesOnly: true) {
            for archive in ctx.children(of: day, directoriesOnly: true) where archive.pathExtension == "xcarchive" {
                let date = ctx.modificationDate(archive)
                let days = ctx.days(since: date) ?? 0
                let stale = days > staleAfterDays
                if let f = try await ctx.measure(
                    archive, rule: self,
                    name: archive.deletingPathExtension().lastPathComponent,
                    detail: stale ? "Archived \(days) days ago" : "Recent archive (\(days) days)",
                    lastUsed: date,
                    selectedByDefault: stale
                ) { out.append(f) }
            }
        }
        return out
    }
}
