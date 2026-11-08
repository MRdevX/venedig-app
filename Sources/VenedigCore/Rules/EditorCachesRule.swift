import Foundation
import VenedigModel

public struct EditorCachesRule: CleanupRule {
    public let id: RuleID = "editor-caches"
    public let name = "Code editor leftovers"
    public let category = JunkCategory.developer
    public let risk = Risk.safe
    public let explanation = "VS Code, Cursor and Windsurf keep downloaded extension packages, logs, and every older version of an updated extension. The editor uses only the version in its extensions.json, so the rest can go. Their HTTP and GPU caches are listed under Electron app caches. Only cleaned while the editor is not running."

    public init() {}

    struct Editor: Sendable { let title: String; let supportFolder: String; let extensionsRel: String; let process: String }

    static let editors = [
        Editor(title: "VS Code", supportFolder: "Code", extensionsRel: ".vscode/extensions", process: "Code"),
        Editor(title: "Cursor", supportFolder: "Cursor", extensionsRel: ".cursor/extensions", process: "Cursor"),
        Editor(title: "Windsurf", supportFolder: "Windsurf", extensionsRel: ".windsurf/extensions", process: "Windsurf"),
    ]
    static let folders = ["CachedExtensionVSIXs", "logs"]

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for editor in Self.editors {
            let support = ctx.paths.applicationSupport.appending(path: editor.supportFolder, directoryHint: .isDirectory)
            for folder in Self.folders {
                if let f = try await ctx.measure(support.appending(path: folder, directoryHint: .isDirectory), rule: self, name: "\(editor.title) \(folder)", detail: "Rebuilt by \(editor.title)", selectedByDefault: true) { out.append(f) }
            }
            let extensions = ctx.paths.home.appending(path: editor.extensionsRel, directoryHint: .isDirectory)
            for (old, kept) in Self.oldVersions(in: extensions, ctx) {
                if let f = try await ctx.measure(old, rule: self, name: "\(editor.title) · \(old.lastPathComponent)", detail: "Replaced by \(kept)", selectedByDefault: true) { out.append(f) }
            }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        guard let editor = Self.editors.first(where: { finding.name.hasPrefix($0.title + " ") }) else { return nil }
        return ctx.processes.isRunning(editor.process) ? "Quit \(editor.title) first" : nil
    }

    struct Manifest: Decodable { let relativeLocation: String? }
    struct Installed { let url: URL; let id: String; let version: String }

    static func oldVersions(in folder: URL, _ ctx: ScanContext) -> [(URL, String)] {
        let installed = ctx.children(of: folder, directoriesOnly: true).compactMap(parse)
        let inUse = (try? Data(contentsOf: folder.appending(path: "extensions.json")))
            .flatMap { try? JSONDecoder().decode([Manifest].self, from: $0) }
            .map { Set($0.compactMap(\.relativeLocation)) }
        var out: [(URL, String)] = []
        for versions in Dictionary(grouping: installed, by: \.id).values where versions.count > 1 {
            let keep: Installed?
            if let inUse {
                keep = versions.first { inUse.contains($0.url.lastPathComponent) }
            } else {
                let newest = Versions.newest(versions.map(\.version))
                keep = versions.first { $0.version == newest }
            }
            guard let keep else { continue }
            for v in versions where v.url != keep.url { out.append((v.url, keep.url.lastPathComponent)) }
        }
        return out.sorted { $0.0.path < $1.0.path }
    }

    static func parse(_ dir: URL) -> Installed? {
        guard let match = dir.lastPathComponent.firstMatch(of: /^(.+?)-(\d+\.\d+.*)$/) else { return nil }
        return Installed(url: dir, id: String(match.1).lowercased(), version: String(match.2))
    }
}
