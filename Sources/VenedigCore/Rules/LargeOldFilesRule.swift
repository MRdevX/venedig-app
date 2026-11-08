import Foundation
import VenedigModel

public struct LargeOldFilesRule: CleanupRule {
    public let id: RuleID = "large-old-files"
    public let name = "Large old files"
    public let category = JunkCategory.largeFiles
    public let risk = Risk.review
    public let explanation = "Single files of 500 MB or more in Desktop, Documents and Movies that have not changed for three months. Never preselected: these are your own files. Inside app bundles, photo libraries and project folders nothing is looked at."

    public var minimumBytes: Int64 = 500_000_000

    public init() {}

    static let staleAfterDays = 90
    static let folders = ["Desktop", "Documents", "Movies"]
    static let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey]

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for folder in Self.folders {
            for file in candidates(in: ctx.paths.home.appending(path: folder, directoryHint: .isDirectory), ctx) {
                let touched = ctx.lastTouched(file)
                guard let days = ctx.days(since: touched), days >= Self.staleAfterDays else { continue }
                if let f = try await ctx.measure(file, rule: self, detail: "\(file.deletingLastPathComponent().lastPathComponent) · untouched for \(days) days", lastUsed: touched, selectedByDefault: false) { out.append(f) }
            }
        }
        return out
    }

    func candidates(in root: URL, _ ctx: ScanContext) -> [URL] {
        let projectRoots = ctx.paths.projectRoots.map { $0.standardizedFileURL.path }
        guard let walk = ctx.fileManager.enumerator(at: root, includingPropertiesForKeys: Self.keys, options: [.skipsPackageDescendants, .skipsHiddenFiles]) else { return [] }
        var out: [URL] = []
        for case let url as URL in walk {
            if projectRoots.contains(url.standardizedFileURL.path) { walk.skipDescendants(); continue }
            guard let values = try? url.resourceValues(forKeys: Set(Self.keys)),
                  values.isRegularFile == true,
                  Int64(values.totalFileAllocatedSize ?? 0) >= minimumBytes else { continue }
            out.append(url)
        }
        return out
    }
}
