import Foundation
import VenedigModel

public struct IOSBackupsRule: CleanupRule {
    public let id: RuleID = "ios-backups"
    public let name = "iPhone and iPad backups"
    public let category = JunkCategory.caches
    public let risk = Risk.destructive
    public let explanation = "Local backups Finder made of an iPhone or iPad, in ~/Library/Application Support/MobileSync/Backup. A removed backup is gone for good, so none is preselected; keep the newest of any device you still use unless it also backs up to iCloud."
    public let requiresFullDiskAccess = true

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let root = ctx.paths.applicationSupport.appending(path: "MobileSync/Backup", directoryHint: .isDirectory)
        var out: [Finding] = []
        for backup in ctx.children(of: root, directoriesOnly: true) {
            let info = NSDictionary(contentsOf: backup.appending(path: "Info.plist"))
            let device = info?["Device Name"] as? String ?? backup.lastPathComponent
            let date = info?["Last Backup Date"] as? Date
            let detail = date.map { "Backed up \($0.formatted(date: .abbreviated, time: .omitted)); gone for good once removed" } ?? "Gone for good once removed"
            if let f = try await ctx.measure(backup, rule: self, name: "\(device) backup", detail: detail, lastUsed: date, selectedByDefault: false) { out.append(f) }
        }
        return out
    }
}
