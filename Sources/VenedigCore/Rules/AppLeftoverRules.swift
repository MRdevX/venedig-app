import Foundation

public struct ClaudeDesktopBuildsRule: CleanupRule {
    public let id: RuleID = "claude-desktop-builds"
    public let name = "Claude desktop caches"
    public let category = JunkCategory.appLeftovers
    public let risk = Risk.review
    public let explanation = "Simulator builds and Electron caches kept by the Claude desktop app. The VM bundle is shown for information and left unselected because re-downloading it is slow."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let root = ctx.paths.applicationSupport.appending(path: "Claude", directoryHint: .isDirectory)
        guard ctx.exists(root) else { return [] }
        var out: [Finding] = []
        let items: [(String, String, Risk, Bool)] = [
            ("simulator-builds", "iOS simulator builds made by Claude sessions", .safe, true),
            ("Cache", "Electron HTTP cache", .safe, true),
            ("Code Cache", "Electron compiled JS cache", .safe, true),
            ("GPUCache", "Electron GPU shader cache", .safe, true),
            ("vm_bundles", "Linux VM image for sandboxed sessions (re-downloaded if removed)", .review, false),
        ]
        for (rel, detail, risk, selected) in items {
            if let f = try await ctx.measure(root.appending(path: rel), rule: self, name: "Claude \(rel)", detail: detail, risk: risk, selectedByDefault: selected) { out.append(f) }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        let electronOwned = ["Cache", "Code Cache", "GPUCache"].contains(finding.url.lastPathComponent)
        return electronOwned && ctx.processes.isRunning("Claude") ? "Quit Claude before clearing its Electron caches" : nil
    }
}

public struct ElectronUpdaterLeftoversRule: CleanupRule {
    public let id: RuleID = "electron-updater-leftovers"
    public let name = "Electron updater leftovers"
    public let category = JunkCategory.appLeftovers
    public let risk = Risk.safe
    public let explanation = "Squirrel/ShipIt keeps the previous app version and downloaded updates in ~/Library/Caches/<bundle>.ShipIt after updating. Safe to remove once the app has relaunched."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for d in ctx.children(of: ctx.paths.caches, directoriesOnly: true) where d.lastPathComponent.hasSuffix(".ShipIt") {
            let bundle = String(d.lastPathComponent.dropLast(".ShipIt".count))
            if let f = try await ctx.measure(d, rule: self, name: bundle, detail: "Leftover update payloads", selectedByDefault: true) { out.append(f) }
        }
        return out
    }
}
