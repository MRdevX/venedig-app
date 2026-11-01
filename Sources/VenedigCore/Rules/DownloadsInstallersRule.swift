import Foundation
import VenedigModel

public struct DownloadsInstallersRule: CleanupRule {
    public let id: RuleID = "downloads-installers"
    public let name = "Installers in Downloads"
    public let category = JunkCategory.downloads
    public let risk = Risk.review
    public let explanation = "Disk images, packages and app archives in ~/Downloads. An installer whose app is already in Applications is preselected once it is a day old; the rest are listed for review."

    public init() {}

    static let installerExtensions: Set<String> = ["dmg", "pkg", "xip", "iso"]
    static let noiseWords = ["installer", "setup", "darwin", "arm64", "x64", "x86", "universal", "macos", "mac", "apple", "silicon"]

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let apps = ctx.paths.applicationFolders
            .flatMap { ctx.children(of: $0, directoriesOnly: true) }
            .filter { $0.pathExtension == "app" }
            .map { (name: $0.deletingPathExtension().lastPathComponent, key: Self.normalize($0.deletingPathExtension().lastPathComponent)) }
        var out: [Finding] = []
        for file in ctx.children(of: ctx.paths.downloads) {
            let ext = file.pathExtension.lowercased()
            guard Self.installerExtensions.contains(ext) || ext == "zip" else { continue }
            let key = Self.normalize(file.deletingPathExtension().lastPathComponent)
            let app = apps.first { Self.matches(key, $0.key) }
            if ext == "zip", app == nil { continue }
            let age = ctx.days(since: ctx.modificationDate(file)) ?? 0
            let installed = app != nil && age >= 1
            let detail = app.map { installed ? "Installer for \($0.name), already installed" : "Downloaded today for \($0.name)" } ?? "Installer; app not found in Applications"
            if let f = try await ctx.measure(file, rule: self, name: file.lastPathComponent, detail: detail, risk: installed ? .safe : .review, selectedByDefault: installed) { out.append(f) }
        }
        return out
    }

    static func normalize(_ name: String) -> String {
        var s = name.lowercased()
        for w in noiseWords { s = s.replacingOccurrences(of: w, with: "") }
        return s.filter(\.isLetter)
    }

    static func matches(_ a: String, _ b: String) -> Bool {
        min(a.count, b.count) >= 4 && (a.hasPrefix(b) || b.hasPrefix(a))
    }
}
