import Foundation
import VenedigModel

public struct GradleCachesRule: CleanupRule {
    public let id: RuleID = "gradle-caches"
    public let name = "Gradle caches"
    public let category = JunkCategory.developer
    public let risk = Risk.safe
    public let explanation = "Downloaded dependencies, transformed artifacts and daemon logs. Gradle re-downloads what the next build needs. Old wrapper distributions are preselected; the newest is kept."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let g = ctx.paths.gradle
        guard ctx.exists(g) else { return [] }
        var out: [Finding] = []
        if let f = try await ctx.measure(g.appending(path: "caches"), rule: self, name: "Gradle dependency cache", detail: "Re-downloaded on next build", selectedByDefault: true) { out.append(f) }
        if let f = try await ctx.measure(g.appending(path: "daemon"), rule: self, name: "Gradle daemon logs", detail: "Daemon registry and logs", selectedByDefault: true) { out.append(f) }
        let dists = ctx.children(of: g.appending(path: "wrapper/dists"), directoriesOnly: true)
        let newest = dists.max { (ctx.modificationDate($0) ?? .distantPast) < (ctx.modificationDate($1) ?? .distantPast) }
        for d in dists {
            let keep = d == newest
            if let f = try await ctx.measure(d, rule: self, name: "Wrapper \(d.lastPathComponent)", detail: keep ? "Newest Gradle distribution" : "Older Gradle distribution", selectedByDefault: !keep) { out.append(f) }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        let blocked = ctx.processes.isRunning("GradleDaemon") || (ctx.processes.isRunning("java") && finding.name.contains("dependency"))
        return blocked ? "A Gradle daemon is running; stop it with `gradle --stop`" : nil
    }
}
