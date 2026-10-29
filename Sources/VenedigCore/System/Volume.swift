import Foundation

public struct VolumeInfo: Sendable {
    public let url: URL
    public let totalBytes: Int64
    // Apple's "important usage" capacity counts purgeable space macOS would reclaim on demand.
    public let availableBytes: Int64
    public let freeBytes: Int64

    public var usedBytes: Int64 { totalBytes - availableBytes }
    public var purgeableBytes: Int64 { max(0, availableBytes - freeBytes) }

    public static func current(for url: URL = FileManager.default.homeDirectoryForCurrentUser) throws -> VolumeInfo {
        let v = try url.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
            .volumeURLKey,
        ])
        return VolumeInfo(
            url: v.volume ?? url,
            totalBytes: Int64(v.volumeTotalCapacity ?? 0),
            availableBytes: v.volumeAvailableCapacityForImportantUsage ?? Int64(v.volumeAvailableCapacity ?? 0),
            freeBytes: Int64(v.volumeAvailableCapacity ?? 0)
        )
    }
}
