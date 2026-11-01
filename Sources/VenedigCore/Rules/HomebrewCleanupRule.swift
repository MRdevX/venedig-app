import Foundation
import VenedigModel

public struct HomebrewCleanupRule: CleanupRule {
    public let id: RuleID = "homebrew-cleanup"
    public let name = "Homebrew old versions"
    public let category = JunkCategory.caches
    public let risk = Risk.safe
    public let explanation = "Outdated formula versions, stale downloads and old portable Ruby kept by Homebrew. Removed with `brew cleanup --prune=all`, which is what Homebrew itself runs periodically."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        guard let brew = Tools.locate("brew", in: ctx) else { return [] }
        let result = try await ctx.shell.run([brew, "cleanup", "-n", "--prune=all"], timeout: 300)
        guard result.ok else { return [] }
        let prefix = (try? await ctx.shell.check([brew, "--prefix"]).output.trimmingCharacters(in: .whitespacesAndNewlines)) ?? "/opt/homebrew"
        return findings(from: result.output, brew: brew, prefix: prefix)
    }

    func findings(from output: String, brew: String, prefix: String) -> [Finding] {
        let lines = output.split(separator: "\n")
        guard let summary = lines.last(where: { $0.contains("would free approximately") }),
              let sizeWord = summary.split(separator: " ").drop(while: { $0 != "approximately" }).dropFirst().first,
              let bytes = ByteParse.bytes(String(sizeWord)), bytes > 0 else { return [] }
        let items = lines.filter { $0.hasPrefix("Would remove") }.count
        return [Finding(
            ruleID: id, category: category,
            url: URL(fileURLWithPath: prefix, isDirectory: true),
            bytes: bytes, itemCount: items, lastUsed: nil,
            name: "Homebrew cleanup", detail: "\(items) old versions and downloads", risk: .safe,
            action: .command([brew, "cleanup", "--prune=all"]),
            selectedByDefault: true
        )]
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        ctx.processes.isRunning("brew") ? "A brew command is already running" : nil
    }
}
