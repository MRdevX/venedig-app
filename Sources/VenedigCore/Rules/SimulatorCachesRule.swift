import Foundation
import VenedigModel

public struct SimulatorCachesRule: CleanupRule {
    public let id: RuleID = "simulator-caches"
    public let name = "Simulator caches"
    public let category = JunkCategory.developer
    public let risk = Risk.safe
    public let explanation = "CoreSimulator's dyld and temp caches. Rebuilt on the next simulator boot."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for name in ["Caches", "Temp"] {
            let url = ctx.paths.coreSimulator.appending(path: name, directoryHint: .isDirectory)
            if let f = try await ctx.measure(url, rule: self, name: "CoreSimulator \(name)", detail: "Regenerated on next boot", selectedByDefault: true) {
                out.append(f)
            }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        ctx.processes.isRunning("Simulator") ? "Quit Simulator first" : nil
    }
}
