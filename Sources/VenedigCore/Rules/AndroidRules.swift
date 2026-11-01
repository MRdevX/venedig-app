import Foundation
import VenedigModel

enum AndroidAVD {
    struct Info { let name: String; let dir: URL; let imageDir: String? }

    static func list(_ ctx: ScanContext) -> [Info] {
        let root = ctx.paths.androidHome.appending(path: "avd", directoryHint: .isDirectory)
        return ctx.children(of: root, directoriesOnly: true).filter { $0.pathExtension == "avd" }.map { dir in
            let ini = dir.appending(path: "config.ini")
            let text = (try? String(contentsOf: ini, encoding: .utf8)) ?? ""
            let image = text.split(separator: "\n").first { $0.hasPrefix("image.sysdir.1=") }
                .map { String($0.dropFirst("image.sysdir.1=".count)).trimmingCharacters(in: .whitespaces) }
            return Info(name: dir.deletingPathExtension().lastPathComponent, dir: dir, imageDir: image?.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        }
    }

    static let emulatorProcesses = ["qemu-system-aarch64", "qemu-system-x86_64", "emulator", "crashpad_handler"]
}

public struct AndroidImagesRule: CleanupRule {
    public let id: RuleID = "android-system-images"
    public let name = "Android system images"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "Emulator OS images from the SDK manager, several GB each. Images no virtual device references are preselected. Re-download from Android Studio's SDK Manager."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let root = ctx.paths.androidSDK.appending(path: "system-images", directoryHint: .isDirectory)
        guard ctx.exists(root) else { return [] }
        let used = Set(AndroidAVD.list(ctx).compactMap(\.imageDir))
        var out: [Finding] = []
        for api in ctx.children(of: root, directoriesOnly: true) {
            for tag in ctx.children(of: api, directoriesOnly: true) {
                for abi in ctx.children(of: tag, directoriesOnly: true) {
                    let rel = "system-images/\(api.lastPathComponent)/\(tag.lastPathComponent)/\(abi.lastPathComponent)"
                    let inUse = used.contains(rel)
                    if let f = try await ctx.measure(
                        abi, rule: self,
                        name: "\(api.lastPathComponent) \(tag.lastPathComponent) \(abi.lastPathComponent)",
                        detail: inUse ? "Used by a virtual device" : "No virtual device uses this image",
                        selectedByDefault: !inUse
                    ) { out.append(f) }
                }
            }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        ctx.processes.anyRunning(AndroidAVD.emulatorProcesses).map { _ in "Quit the Android emulator first" }
    }
}

public struct AndroidAVDSnapshotsRule: CleanupRule {
    public let id: RuleID = "android-avd-snapshots"
    public let name = "Android emulator snapshots"
    public let category = JunkCategory.developer
    public let risk = Risk.safe
    public let explanation = "Quick-boot RAM snapshots of each virtual device. The emulator cold-boots once and saves a fresh one."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for avd in AndroidAVD.list(ctx) {
            let snaps = avd.dir.appending(path: "snapshots", directoryHint: .isDirectory)
            if let f = try await ctx.measure(snaps, rule: self, name: "\(avd.name) snapshots", detail: "Quick-boot state; emulator will cold boot once", selectedByDefault: true) {
                out.append(f)
            }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        ctx.processes.anyRunning(AndroidAVD.emulatorProcesses).map { _ in "Quit the Android emulator first" }
    }
}
