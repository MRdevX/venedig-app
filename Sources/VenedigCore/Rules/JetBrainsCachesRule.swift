import Foundation
import VenedigModel

public struct JetBrainsCachesRule: CleanupRule {
    public let id: RuleID = "jetbrains-caches"
    public let name = "JetBrains IDE caches"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "Indexes, compiler output and logs of IntelliJ-based IDEs and Android Studio. The IDE rebuilds them on the next launch, which takes a few minutes, so nothing is preselected."

    public init() {}

    static let jetBrainsFolder = "JetBrains"
    static let googleFolder = "Google"
    static let vendorFolders: Set<String> = [jetBrainsFolder, googleFolder]
    static let ideProcesses = ["studio", "idea", "Android Studio", "IntelliJ IDEA", "WebStorm", "PyCharm", "GoLand", "CLion", "Rider", "RubyMine", "PhpStorm", "DataGrip"]

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for (base, kind) in [(ctx.paths.caches, "caches"), (ctx.paths.logs, "logs")] {
            let ides = ctx.children(of: base.appending(path: Self.jetBrainsFolder), directoriesOnly: true)
                + ctx.children(of: base.appending(path: Self.googleFolder), directoriesOnly: true).filter { $0.lastPathComponent.hasPrefix("AndroidStudio") }
            for ide in ides {
                if let f = try await ctx.measure(ide, rule: self, name: "\(ide.lastPathComponent) \(kind)", detail: "Rebuilt on next launch", selectedByDefault: false) { out.append(f) }
            }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        ctx.processes.anyRunning(Self.ideProcesses).map { "Quit \($0) first" }
    }
}
