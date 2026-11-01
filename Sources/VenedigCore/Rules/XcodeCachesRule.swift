import Foundation
import VenedigModel

public struct XcodeCachesRule: CleanupRule {
    public let id: RuleID = "xcode-caches"
    public let name = "Xcode side caches"
    public let category = JunkCategory.developer
    public let risk = Risk.safe
    public let explanation = "The clang module cache in your temp folder, Xcode's own cache, SwiftUI preview simulators, Interface Builder support, loose products and device logs. All rebuilt on demand. The coding-assistant models are shown but left unselected because re-downloading them is slow."

    public init() {}

    struct Entry: Sendable { let url: @Sendable (Paths) -> URL; let name: String; let detail: String; let risk: Risk; let selected: Bool; let buildSensitive: Bool }

    static let entries: [Entry] = [
        Entry(url: { $0.tmpSibling("C").appending(path: "clang") }, name: "Clang module cache", detail: "Precompiled modules for clang and swiftc", risk: .safe, selected: true, buildSensitive: true),
        Entry(url: { $0.caches.appending(path: "com.apple.dt.Xcode") }, name: "Xcode cache", detail: "Downloaded documentation indexes and misc caches", risk: .safe, selected: true, buildSensitive: false),
        Entry(url: { $0.xcode.appending(path: "UserData/Previews/Simulator Devices") }, name: "SwiftUI preview simulators", detail: "Hidden simulators used by canvas previews", risk: .safe, selected: true, buildSensitive: true),
        Entry(url: { $0.xcode.appending(path: "UserData/IB Support") }, name: "Interface Builder support", detail: "Storyboard rendering caches", risk: .safe, selected: true, buildSensitive: false),
        Entry(url: { $0.xcode.appending(path: "Products") }, name: "Xcode products", detail: "Loose build products", risk: .safe, selected: true, buildSensitive: false),
        Entry(url: { $0.xcode.appending(path: "DeviceLogs") }, name: "Device logs", detail: "Logs copied from connected devices", risk: .safe, selected: true, buildSensitive: false),
        Entry(url: { $0.xcode.appending(path: "CodingAssistant") }, name: "Coding assistant models", detail: "Downloaded again on demand", risk: .review, selected: false, buildSensitive: false),
    ]

    static let buildProcesses = ["Xcode", "clang", "swift-frontend", "swift-build", "SourceKitService"]

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for e in Self.entries {
            if let f = try await ctx.measure(e.url(ctx.paths), rule: self, name: e.name, detail: e.detail, risk: e.risk, selectedByDefault: e.selected) { out.append(f) }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        guard Self.entries.first(where: { $0.name == finding.name })?.buildSensitive == true else { return nil }
        return ctx.processes.anyRunning(Self.buildProcesses).map { "Finish builds and quit Xcode first (\($0) is running)" }
    }
}
