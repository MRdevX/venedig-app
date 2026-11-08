import Foundation
import VenedigModel

public struct AppCachesRule: CleanupRule {
    public let id: RuleID = "app-caches"
    public let name = "App caches"
    public let category = JunkCategory.caches
    public let risk = Risk.safe
    public let explanation = "Folders apps keep in ~/Library/Caches, each rebuilt by its app when needed. Folders of known third-party apps are preselected; folders whose owner is unclear are listed for review. Apple's own caches and folders other rules list are left out. Only cleaned while the owning app is not running."

    public init() {}

    static let claimed = Browsers.cacheFolders
        .union(JetBrainsCachesRule.vendorFolders)
        .union(PackageManagerCachesRule.claimedCacheFolders)

    static func isClaimed(_ name: String) -> Bool {
        name.hasPrefix("com.apple.") || name.hasPrefix(".") || ElectronUpdaterLeftoversRule.claims(name) || claimed.contains(name)
    }

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let inventory = AppInventory(paths: ctx.paths)
        var out: [Finding] = []
        for folder in ctx.children(of: ctx.paths.caches, directoriesOnly: true) where !Self.isClaimed(folder.lastPathComponent) {
            let name = folder.lastPathComponent
            let owner = Self.owner(of: name, in: inventory)
            let known = owner != nil || AppInventory.bundleID(inLibraryItem: name) != nil
            let detail = owner.map { "Rebuilt by \($0.name)" } ?? (known ? "Cache of an app that is no longer installed" : "Owner unclear")
            if let f = try await ctx.measure(folder, rule: self, name: owner.map { "\($0.name) cache" } ?? name, detail: detail, risk: known ? .safe : .review, selectedByDefault: known) { out.append(f) }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        let name = finding.url.lastPathComponent
        let owner = Self.owner(of: name, in: AppInventory(paths: ctx.paths))
        let candidates = [owner?.executable, owner?.name, name].compactMap { $0 }
        return ctx.processes.anyRunning(candidates).map { "Quit \(owner?.name ?? $0) first" }
    }

    static func owner(of name: String, in inventory: AppInventory) -> InstalledApp? {
        inventory.owner(ofLibraryItem: name) ?? inventory.apps.first { $0.name == name || $0.executable == name }
    }
}
