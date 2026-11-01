import Foundation
import VenedigModel

public struct BrowserCachesRule: CleanupRule {
    public let id: RuleID = "browser-caches"
    public let name = "Browser caches"
    public let category = JunkCategory.caches
    public let risk = Risk.safe
    public let explanation = "HTTP and code caches of Chrome, Brave, Edge, Vivaldi, Arc, Chromium and Firefox in ~/Library/Caches. Pages load from the network again once; sign-ins and history are not touched. Only cleaned while that browser is not running."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for b in Browsers.all {
            let url = ctx.paths.caches.appending(path: b.cacheDir, directoryHint: .isDirectory)
            if let f = try await ctx.measure(url, rule: self, name: "\(b.title) cache", detail: "Cached pages, scripts and images", selectedByDefault: true) { out.append(f) }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        let rel = finding.url.path.replacingOccurrences(of: ctx.paths.caches.path + "/", with: "")
        return Browsers.matching(cacheDir: rel)?.quitMessage(ctx.processes)
    }
}
