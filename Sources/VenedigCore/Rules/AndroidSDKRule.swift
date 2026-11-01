import Foundation
import VenedigModel

public struct AndroidSDKRule: CleanupRule {
    public let id: RuleID = "android-sdk-versions"
    public let name = "Android SDK versions"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "Build-tools, platforms and NDK releases older than the newest installed one, API sources, and SDK download leftovers. Older releases are listed for review because a project may still pin them; download leftovers and caches are preselected."

    public init() {}

    static let versionedFamilies = ["build-tools", "platforms", "ndk"]
    static let blockingProcesses = AndroidAVD.emulatorProcesses + ["GradleDaemon", "studio", "Android Studio"]

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let sdk = ctx.paths.androidSDK
        guard ctx.exists(sdk) else { return [] }
        var out: [Finding] = []
        for family in Self.versionedFamilies {
            let versions = ctx.children(of: sdk.appending(path: family), directoriesOnly: true)
            guard let newest = Versions.newest(versions.map(\.lastPathComponent)) else { continue }
            for v in versions where v.lastPathComponent != newest {
                if let f = try await ctx.measure(v, rule: self, name: "\(family) \(v.lastPathComponent)", detail: "Older than \(newest)", selectedByDefault: false) { out.append(f) }
            }
        }
        for src in ctx.children(of: sdk.appending(path: "sources"), directoriesOnly: true) {
            if let f = try await ctx.measure(src, rule: self, name: "sources \(src.lastPathComponent)", detail: "API sources used only for code navigation", selectedByDefault: false) { out.append(f) }
        }
        let leftovers = [
            (sdk.appending(path: ".temp"), "SDK download temp"),
            (sdk.appending(path: ".downloadIntermediates"), "SDK partial downloads"),
            (ctx.paths.androidHome.appending(path: "cache"), "Android tools cache"),
            (ctx.paths.androidHome.appending(path: "build-cache"), "Android build cache"),
        ]
        for (url, name) in leftovers {
            if let f = try await ctx.measure(url, rule: self, name: name, detail: "Recreated on demand", risk: .safe, selectedByDefault: true) { out.append(f) }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        ctx.processes.anyRunning(Self.blockingProcesses).map { "Quit the emulator, Gradle daemon and Android Studio first (\($0) is running)" }
    }
}
