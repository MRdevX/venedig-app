import Foundation
import VenedigModel

public struct ElectronCachesRule: CleanupRule {
    public let id: RuleID = "electron-caches"
    public let name = "Electron app caches"
    public let category = JunkCategory.caches
    public let risk = Risk.safe
    public let explanation = "Chromium-based desktop apps (Cursor, VS Code, Linear, Slack, Claude, Notion…) keep HTTP, compiled-script and GPU caches in Application Support. Rebuilt on the next launch. Only cleaned while the app is not running."

    public init() {}

    static let signature = ["Code Cache", "GPUCache"]
    static let cacheFolders = ["Cache", "Code Cache", "GPUCache", "DawnCache", "DawnWebGPUCache", "DawnGraphiteCache", "GraphiteDawnCache", "CachedData"]

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for app in ctx.children(of: ctx.paths.applicationSupport, directoriesOnly: true) {
            guard Self.isElectronProfile(app, ctx) else { continue }
            for folder in Self.cacheFolders {
                if let f = try await ctx.measure(app.appending(path: folder, directoryHint: .isDirectory), rule: self, name: "\(app.lastPathComponent) · \(folder)", detail: "Rebuilt by \(app.lastPathComponent) on launch", selectedByDefault: true) { out.append(f) }
            }
        }
        return out
    }

    static func isElectronProfile(_ folder: URL, _ ctx: ScanContext) -> Bool {
        signature.contains { ctx.exists(folder.appending(path: $0)) }
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        let app = finding.url.deletingLastPathComponent().lastPathComponent
        return ctx.processes.anyRunning([app, "\(app) Helper"]).map { _ in "Quit \(app) first" }
    }
}
