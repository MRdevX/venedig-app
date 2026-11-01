import Foundation
import VenedigModel

public struct XcodeDeviceSupportRule: CleanupRule {
    public let id: RuleID = "xcode-device-support"
    public let name = "Device support symbols"
    public let category = JunkCategory.developer
    public let risk = Risk.safe
    public let explanation = "Debug symbols Xcode copies from each physical device OS version you connect. Re-copied automatically the next time such a device is plugged in. The newest version per platform is kept unselected."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for platform in ["iOS", "tvOS", "watchOS", "visionOS"] {
            let root = ctx.paths.xcode.appending(path: "\(platform) DeviceSupport", directoryHint: .isDirectory)
            let versions = ctx.children(of: root, directoriesOnly: true)
            let newest = versions.max { (ctx.modificationDate($0) ?? .distantPast) < (ctx.modificationDate($1) ?? .distantPast) }
            for v in versions {
                let isNewest = v == newest
                if let f = try await ctx.measure(
                    v, rule: self,
                    name: "\(platform) \(v.lastPathComponent)",
                    detail: isNewest ? "Newest \(platform) symbols on this Mac" : "Older \(platform) symbols",
                    selectedByDefault: !isNewest
                ) { out.append(f) }
            }
        }
        return out
    }
}
