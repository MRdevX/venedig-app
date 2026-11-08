import Foundation
import VenedigModel

// A folder is only junk next to a marker that proves it is generated output; `build` alone can be source.
public struct BuildArtifactsRule: CleanupRule {
    public let id: RuleID = "build-artifacts"
    public let name = "Project build artifacts"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "node_modules, .next, .build, target, Pods and similar folders in your project roots. Restored by the project's install or build command. Folders in projects untouched for a month are preselected."
    public var staleAfterDays = 30
    public var maxDepth = 6

    public init() {}

    static let markers: [String: [String]] = [
        "node_modules": ["package.json"],
        ".next": ["package.json"],
        ".nuxt": ["package.json"],
        ".turbo": ["package.json"],
        ".nx": ["nx.json"],
        ".parcel-cache": ["package.json"],
        "dist": ["package.json"],
        ".build": ["Package.swift"],
        "target": ["Cargo.toml", "pom.xml"],
        "build": ["build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts", "CMakeLists.txt", "pubspec.yaml"],
        ".gradle": ["build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts"],
        "Pods": ["Podfile"],
        ".dart_tool": ["pubspec.yaml"],
        ".venv": ["pyproject.toml", "requirements.txt", "setup.py"],
        "venv": ["pyproject.toml", "requirements.txt", "setup.py"],
        "__pycache__": [],
        "DerivedData": ["*.xcodeproj", "*.xcworkspace"],
        ".pytest_cache": ["pyproject.toml", "setup.py", "pytest.ini"],
        ".mypy_cache": ["pyproject.toml", "setup.py", "mypy.ini"],
    ]

    static let neverDescend: Set<String> = [".git", ".claude", "Library", ".Trash"]

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        let git = GitInfo(shell: ctx.shell)
        var projectAge: [URL: Date?] = [:]

        for root in ctx.paths.projectRoots {
            var frontier: [(URL, Int)] = [(root, 0)]
            while let (dir, depth) = frontier.popLast() {
                for child in ctx.children(of: dir, directoriesOnly: true) {
                    let n = child.lastPathComponent
                    if Self.neverDescend.contains(n) { continue }
                    if let markers = Self.markers[n], hasMarker(markers, in: dir, ctx: ctx) {
                        let last: Date?
                        if let cached = projectAge[dir] { last = cached } else {
                            last = await git.lastCommitDate(dir) ?? ctx.modificationDate(dir)
                            projectAge[dir] = last
                        }
                        let days = ctx.days(since: last) ?? 0
                        let stale = days >= staleAfterDays
                        if let f = try await ctx.measure(
                            child, rule: self,
                            name: "\(dir.lastPathComponent)/\(n)",
                            detail: stale ? "Project untouched for \(days) days" : "Project active (\(days)d since last change)",
                            lastUsed: last,
                            selectedByDefault: stale
                        ) { out.append(f) }
                        continue // never descend into artifact folders
                    }
                    if depth < maxDepth, !n.hasPrefix(".") {
                        frontier.append((child, depth + 1))
                    }
                }
            }
        }
        return out
    }

    func hasMarker(_ markers: [String], in dir: URL, ctx: ScanContext) -> Bool {
        if markers.isEmpty { return true }
        for m in markers {
            if m.hasPrefix("*.") {
                let ext = String(m.dropFirst(2))
                if ctx.children(of: dir).contains(where: { $0.pathExtension == ext }) { return true }
            } else if ctx.exists(dir.appending(path: m)) {
                return true
            }
        }
        return false
    }
}
