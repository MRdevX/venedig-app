import Foundation
import VenedigModel

public struct OrphanedAppDataRule: CleanupRule {
    public let id: RuleID = "orphaned-app-data"
    public let name = "Data of removed apps"
    public let category = JunkCategory.appLeftovers
    public let risk = Risk.review
    public let explanation = "Folders and settings in ~/Library named after an app ID (com.vendor.app) that no installed app and no app of the same vendor uses. Usually left behind by an app dragged to the Trash. Listed for review, since a helper installed outside Applications may still own one. Caches are listed under Caches instead."

    public init() {}

    struct Location { let rel: String; let plistsOnly: Bool }

    static let locations = [
        Location(rel: "Application Support", plistsOnly: false),
        Location(rel: "Containers", plistsOnly: false),
        Location(rel: "Group Containers", plistsOnly: false),
        Location(rel: "Saved Application State", plistsOnly: false),
        Location(rel: "HTTPStorages", plistsOnly: false),
        Location(rel: "WebKit", plistsOnly: false),
        Location(rel: "Preferences", plistsOnly: true),
        Location(rel: "LaunchAgents", plistsOnly: true),
    ]

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let inventory = AppInventory(paths: ctx.paths)
        var out: [Finding] = []
        for location in Self.locations {
            let folder = ctx.paths.library.appending(path: location.rel, directoryHint: .isDirectory)
            for item in ctx.children(of: folder) where inventory.isOrphan(item.lastPathComponent) {
                if location.plistsOnly, item.pathExtension != "plist" { continue }
                guard !ElectronCachesRule.isElectronProfile(item, ctx), let appID = AppInventory.bundleID(inLibraryItem: item.lastPathComponent) else { continue }
                if let f = try await ctx.measure(item, rule: self, name: "\(appID) · \(location.rel)", detail: "No installed app uses \(appID)", selectedByDefault: false) { out.append(f) }
            }
        }
        return out
    }
}
