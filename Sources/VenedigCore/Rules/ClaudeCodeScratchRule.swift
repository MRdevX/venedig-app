import Foundation
import VenedigModel

public struct ClaudeCodeScratchRule: CleanupRule {
    public let id: RuleID = "claude-code-scratch"
    public let name = "Claude Code scratch folders"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "Claude Code keeps a scratch folder per project under /private/tmp/claude-<uid>. Folders with no file changes for a week belong to finished sessions and are preselected; recent ones may still be in use."

    public var staleAfterDays = 7

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let root = ctx.paths.systemTmp.appending(path: "claude-\(getuid())", directoryHint: .isDirectory)
        var out: [Finding] = []
        for d in ctx.children(of: root, directoriesOnly: true) {
            if let f = try await ctx.measure(d, rule: self, name: projectName(d.lastPathComponent, home: ctx.paths.home), classify: { size in
                let days = ctx.days(since: size.newestModification ?? ctx.modificationDate(d)) ?? 0
                let stale = days >= staleAfterDays
                return ScanContext.Classification(
                    detail: stale ? "No session activity for \(days) days" : "Active in the last \(staleAfterDays) days",
                    risk: stale ? .safe : .review,
                    selectedByDefault: stale
                )
            }) { out.append(f) }
        }
        return out
    }

    func projectName(_ folder: String, home: URL) -> String {
        if let r = folder.range(of: "--", options: .backwards) {
            let tail = folder[r.upperBound...]
            return String(tail.hasPrefix("claude-worktrees-") ? tail.dropFirst("claude-worktrees-".count) : tail)
        }
        let prefix = home.path.replacingOccurrences(of: "/", with: "-") + "-"
        return folder.hasPrefix(prefix) ? String(folder.dropFirst(prefix.count)) : folder
    }
}
