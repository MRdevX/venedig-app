import Foundation
import VenedigModel

public struct XcodeDerivedDataRule: CleanupRule {
    public let id: RuleID = "xcode-derived-data"
    public let name = "Xcode DerivedData"
    public let category = JunkCategory.developer
    public let risk = Risk.safe
    public let explanation = "Intermediate build products, indexes and module caches. Xcode recreates them on the next build; the only cost is a slower first build per project."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let root = ctx.paths.xcode.appending(path: "DerivedData", directoryHint: .isDirectory)
        var out: [Finding] = []
        for child in ctx.children(of: root, directoriesOnly: true) {
            let n = child.lastPathComponent
            let isModuleCache = n == "ModuleCache.noindex"
            let project = isModuleCache ? "Shared module cache" : projectName(n)
            let detail: String
            if isModuleCache {
                detail = "Clang/Swift module cache shared by all projects"
            } else if let days = ctx.days(since: ctx.modificationDate(child)) {
                detail = days == 0 ? "Built today" : "Last built \(days) day\(days == 1 ? "" : "s") ago"
            } else {
                detail = "Build products"
            }
            if let f = try await ctx.measure(child, rule: self, name: project, detail: detail, selectedByDefault: true) {
                out.append(f)
            }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        ctx.processes.isRunning("Xcode") ? "Quit Xcode before removing DerivedData" : nil
    }

    // Xcode names the folder <project>-<28 character hash>.
    func projectName(_ folder: String) -> String {
        guard let dash = folder.lastIndex(of: "-"), folder.distance(from: dash, to: folder.endIndex) == 29 else { return folder }
        return String(folder[..<dash])
    }
}
