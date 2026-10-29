import Foundation

public struct NodeCompileCacheRule: CleanupRule {
    public let id: RuleID = "node-compile-cache"
    public let name = "Node compile cache"
    public let category = JunkCategory.systemTemp
    public let risk = Risk.safe
    public let explanation = "Node's on-disk V8 compile cache and tsx transpile cache in your temp folder. Regenerated transparently."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        let t = ctx.paths.tmpDir
        if let f = try await ctx.measure(t.appending(path: "node-compile-cache"), rule: self, name: "node-compile-cache", detail: "V8 code cache", selectedByDefault: true) { out.append(f) }
        for d in ctx.children(of: t, directoriesOnly: true) where d.lastPathComponent.hasPrefix("tsx-") {
            if let f = try await ctx.measure(d, rule: self, name: d.lastPathComponent, detail: "tsx transpile cache", selectedByDefault: true) { out.append(f) }
        }
        return out
    }
}

public struct BrowserCodeSignClonesRule: CleanupRule {
    public let id: RuleID = "browser-code-sign-clones"
    public let name = "Browser code-sign clones"
    public let category = JunkCategory.systemTemp
    public let risk = Risk.safe
    public let explanation = "Chromium browsers clone their own app bundle into the temp folder so updates can be verified while running. Stale clones from previous versions stay behind. Only cleaned while that browser is not running."

    public init() {}

    static let browsers: [(prefix: String, process: String, title: String)] = [
        ("com.google.Chrome", "Google Chrome", "Chrome"),
        ("com.brave.Browser", "Brave Browser", "Brave"),
        ("com.microsoft.edgemac", "Microsoft Edge", "Edge"),
        ("com.vivaldi.Vivaldi", "Vivaldi", "Vivaldi"),
        ("company.thebrowser.Browser", "Arc", "Arc"),
        ("org.chromium.Chromium", "Chromium", "Chromium"),
    ]

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let x = ctx.paths.tmpSibling("X")
        var out: [Finding] = []
        for d in ctx.children(of: x, directoriesOnly: true) where d.lastPathComponent.hasSuffix(".code_sign_clone") {
            let b = Self.browsers.first { d.lastPathComponent.hasPrefix($0.prefix) }
            if let f = try await ctx.measure(d, rule: self, name: "\(b?.title ?? d.lastPathComponent) clone", detail: "Code-signing clone of the app bundle", selectedByDefault: true) { out.append(f) }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        guard let b = Self.browsers.first(where: { finding.url.lastPathComponent.hasPrefix($0.prefix) }) else { return nil }
        return ctx.processes.isRunning(b.process) ? "Quit \(b.title) first" : nil
    }
}
