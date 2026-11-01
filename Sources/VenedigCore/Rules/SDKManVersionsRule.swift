import Foundation
import VenedigModel

public struct SDKManVersionsRule: CleanupRule {
    public let id: RuleID = "sdkman-versions"
    public let name = "SDKMAN unused versions"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "SDK versions installed by SDKMAN that are not the current one for their candidate (java, gradle, kotlin…). Listed for review because a project's .sdkmanrc may still pin one."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let root = ctx.paths.home.appending(path: ".sdkman/candidates", directoryHint: .isDirectory)
        var out: [Finding] = []
        for candidate in ctx.children(of: root, directoriesOnly: true) {
            let link = candidate.appending(path: "current")
            let current = (try? ctx.fileManager.destinationOfSymbolicLink(atPath: link.path)).map { ($0 as NSString).lastPathComponent }
            for v in ctx.children(of: candidate, directoriesOnly: true) where v.lastPathComponent != "current" && v.lastPathComponent != current {
                let detail = current.map { "Not the current \(candidate.lastPathComponent) (\($0))" } ?? "No current \(candidate.lastPathComponent) is set"
                if let f = try await ctx.measure(v, rule: self, name: "\(candidate.lastPathComponent) \(v.lastPathComponent)", detail: detail, selectedByDefault: false) { out.append(f) }
            }
        }
        return out
    }
}
