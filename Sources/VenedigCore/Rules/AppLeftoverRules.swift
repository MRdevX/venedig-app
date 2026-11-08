import Foundation
import VenedigModel

public struct ElectronUpdaterLeftoversRule: CleanupRule {
    public let id: RuleID = "electron-updater-leftovers"
    public let name = "Electron updater leftovers"
    public let category = JunkCategory.appLeftovers
    public let risk = Risk.safe
    public let explanation = "Squirrel/ShipIt keeps the previous app version in ~/Library/Caches/<bundle>.ShipIt and electron-updater keeps downloaded installers in ~/Library/Caches/<app>-updater. Safe to remove once the app has relaunched."

    public init() {}

    static func claims(_ name: String) -> Bool {
        name.hasSuffix(".ShipIt") || name.hasSuffix("-updater")
    }

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for d in ctx.children(of: ctx.paths.caches, directoriesOnly: true) {
            let n = d.lastPathComponent
            if n.hasSuffix(".ShipIt") {
                if let f = try await ctx.measure(d, rule: self, name: String(n.dropLast(".ShipIt".count)), detail: "Leftover update payloads", selectedByDefault: true) { out.append(f) }
            } else if n.hasSuffix("-updater") {
                let app = n.dropLast("-updater".count).drop { $0 == "@" }
                if let f = try await ctx.measure(d, rule: self, name: "\(app) updater downloads", detail: "Installers kept by electron-updater", selectedByDefault: true) { out.append(f) }
            }
        }
        return out
    }
}
