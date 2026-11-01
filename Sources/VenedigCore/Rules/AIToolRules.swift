import Foundation
import VenedigModel

public struct ClaudeDesktopRule: CleanupRule {
    public let id: RuleID = "claude-desktop"
    public let name = "Claude desktop leftovers"
    public let category = JunkCategory.caches
    public let risk = Risk.review
    public let explanation = "Simulator builds and superseded Claude Code versions bundled by the Claude desktop app are preselected. The Linux VM images are listed for review because re-downloading them is slow."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let root = ctx.paths.applicationSupport.appending(path: "Claude", directoryHint: .isDirectory)
        guard ctx.exists(root) else { return [] }
        var out: [Finding] = []
        let items: [(String, String, Risk, Bool)] = [
            ("simulator-builds", "iOS simulator builds made by Claude sessions", .safe, true),
            ("vm_bundles", "Linux VM image for sandboxed sessions (re-downloaded if removed)", .review, false),
            ("claude-code-vm", "VM image for Claude Code cloud sessions (re-downloaded if removed)", .review, false),
        ]
        for (rel, detail, risk, selected) in items {
            if let f = try await ctx.measure(root.appending(path: rel), rule: self, name: "Claude \(rel)", detail: detail, risk: risk, selectedByDefault: selected) { out.append(f) }
        }
        let versions = ctx.children(of: root.appending(path: "claude-code"), directoriesOnly: true)
        if let newest = Versions.newest(versions.map(\.lastPathComponent)) {
            for v in versions where v.lastPathComponent != newest {
                if let f = try await ctx.measure(v, rule: self, name: "Claude Code \(v.lastPathComponent)", detail: "Superseded by \(newest)", risk: .safe, selectedByDefault: true) { out.append(f) }
            }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        finding.url.lastPathComponent != "simulator-builds" && ctx.processes.isRunning("Claude") ? "Quit Claude first" : nil
    }
}

public struct AgentRuntimesRule: CleanupRule {
    public let id: RuleID = "agent-runtimes"
    public let name = "AI agent runtimes"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "Sandbox runtimes and working copies kept by coding agents: the Codex runtime and Cursor's background-agent worker. Both are rebuilt on demand but are large downloads, so they are listed for review only."

    public init() {}

    struct Entry: Sendable { let url: @Sendable (Paths) -> URL; let name: String; let detail: String; let process: String }

    static let entries: [Entry] = [
        Entry(url: { $0.home.appending(path: ".cache/codex-runtimes") }, name: "Codex runtime", detail: "Sandbox runtime downloaded by Codex", process: "codex"),
        Entry(url: { $0.applicationSupport.appending(path: "Cursor/User/globalStorage/anysphere.cursor-agent-worker") }, name: "Cursor agent worker", detail: "Working copies used by Cursor background agents", process: "Cursor"),
    ]

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for e in Self.entries {
            if let f = try await ctx.measure(e.url(ctx.paths), rule: self, name: e.name, detail: e.detail, selectedByDefault: false) { out.append(f) }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        guard let e = Self.entries.first(where: { $0.name == finding.name }), ctx.processes.isRunning(e.process) else { return nil }
        return "Quit \(e.process) first"
    }
}
