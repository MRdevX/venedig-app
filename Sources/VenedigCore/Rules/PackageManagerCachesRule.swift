import Foundation
import VenedigModel

public struct PackageManagerCachesRule: CleanupRule {
    public let id: RuleID = "package-manager-caches"
    public let name = "Package manager caches"
    public let category = JunkCategory.caches
    public let risk = Risk.safe
    public let explanation = "Download caches of npm, pnpm, Yarn, Bun, Deno, pip, uv, SwiftPM, CocoaPods, Carthage, Maven, Terraform and Homebrew. Everything is re-fetched on demand. pnpm's content store is hard-linked into node_modules, so removing it does not break installed projects."

    public init() {}

    struct Entry { let rel: String; let name: String; let detail: String; let risk: Risk; let selected: Bool }

    static let entries: [Entry] = [
        Entry(rel: ".npm/_cacache", name: "npm cache", detail: "Tarballs and metadata", risk: .safe, selected: true),
        Entry(rel: ".npm/_npx", name: "npx cache", detail: "One-off package runs", risk: .safe, selected: true),
        Entry(rel: "Library/pnpm/store", name: "pnpm content store", detail: "Hard-linked into projects; re-fetched on install", risk: .review, selected: false),
        Entry(rel: "Library/Caches/pnpm", name: "pnpm metadata cache", detail: "Registry metadata", risk: .safe, selected: true),
        Entry(rel: ".cache/yarn", name: "Yarn cache", detail: "Yarn 1 offline mirror", risk: .safe, selected: true),
        Entry(rel: "Library/Caches/Yarn", name: "Yarn cache (macOS)", detail: "Yarn 1 cache in Library", risk: .safe, selected: true),
        Entry(rel: ".yarn/berry/cache", name: "Yarn Berry cache", detail: "Global zip cache", risk: .safe, selected: true),
        Entry(rel: ".cache/pip", name: "pip cache", detail: "Wheels and HTTP cache", risk: .safe, selected: true),
        Entry(rel: ".cache/uv", name: "uv cache", detail: "Python wheels", risk: .safe, selected: true),
        Entry(rel: ".cache/puppeteer", name: "Puppeteer browsers", detail: "Downloaded Chromium builds", risk: .safe, selected: true),
        Entry(rel: "Library/Caches/ms-playwright", name: "Playwright browsers", detail: "Re-run `npx playwright install`", risk: .review, selected: false),
        Entry(rel: "Library/Caches/org.swift.swiftpm", name: "SwiftPM cache", detail: "Package repositories and manifests", risk: .safe, selected: true),
        Entry(rel: "Library/org.swift.swiftpm", name: "SwiftPM security/config", detail: "Fingerprints and mirrors", risk: .review, selected: false),
        Entry(rel: ".cocoapods/repos", name: "CocoaPods specs", detail: "Spec repos, re-cloned by `pod install`", risk: .safe, selected: true),
        Entry(rel: "Library/Caches/CocoaPods", name: "CocoaPods cache", detail: "Downloaded pods", risk: .safe, selected: true),
        Entry(rel: ".m2/repository", name: "Maven repository", detail: "Re-downloaded by Maven/Gradle", risk: .review, selected: false),
        Entry(rel: "Library/Caches/Homebrew", name: "Homebrew downloads", detail: "Bottles and casks; `brew cleanup` also clears this", risk: .safe, selected: true),
        Entry(rel: ".cargo/registry/cache", name: "Cargo crate cache", detail: "Crate archives", risk: .safe, selected: true),
        Entry(rel: ".cache/go-build", name: "Go build cache", detail: "Compiled packages", risk: .safe, selected: true),
        Entry(rel: "go/pkg/mod/cache", name: "Go module cache", detail: "Downloaded modules", risk: .safe, selected: true),
        Entry(rel: ".pub-cache", name: "Dart pub cache", detail: "Re-fetched by `flutter pub get`", risk: .review, selected: false),
        Entry(rel: ".sdkman/archives", name: "SDKMAN archives", detail: "Installer zips, not the installed SDKs", risk: .safe, selected: true),
        Entry(rel: ".sdkman/tmp", name: "SDKMAN temp", detail: "Leftover downloads", risk: .safe, selected: true),
        Entry(rel: ".nvm/.cache", name: "nvm download cache", detail: "Node tarballs", risk: .safe, selected: true),
        Entry(rel: ".bun/install/cache", name: "Bun cache", detail: "Packages installed by `bun install`", risk: .safe, selected: true),
        Entry(rel: "Library/Caches/deno", name: "Deno cache", detail: "Remote modules and compiled code", risk: .safe, selected: true),
        Entry(rel: "Library/Caches/org.carthage.CarthageKit", name: "Carthage cache", detail: "Downloaded dependencies and binaries", risk: .safe, selected: true),
        Entry(rel: ".terraform.d/plugin-cache", name: "Terraform plugin cache", detail: "Providers, re-downloaded by `terraform init`", risk: .safe, selected: true),
    ]

    static var claimedCacheFolders: Set<String> {
        let prefix = "Library/Caches/"
        return Set(entries.map(\.rel).filter { $0.hasPrefix(prefix) }.compactMap { $0.dropFirst(prefix.count).split(separator: "/").first.map(String.init) })
    }

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for e in Self.entries {
            let url = ctx.paths.home.appending(path: e.rel, directoryHint: .isDirectory)
            if let f = try await ctx.measure(url, rule: self, name: e.name, detail: e.detail, risk: e.risk, selectedByDefault: e.selected) {
                out.append(f)
            }
        }
        return out
    }
}
