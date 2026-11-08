import Foundation
import VenedigModel

public enum RemoteProtocol {
    public static let version = 2
    public static let serviceType = "_venedig._tcp"
}

public enum RemoteCommand: Sendable, Codable, Equatable {
    case hello(version: Int, deviceName: String, pairing: Bool)
    case scan
    case cancelScan
    case setSelected(ids: [UUID], on: Bool)
    case clean(CleanMode)
    case cancelClean
    case emptyTrash
    case dismissDone
}

public enum RemoteUpdate: Sendable, Codable, Equatable {
    case welcome(RemoteSnapshot)
    case paired(hostKey: Data)
    case status(RemoteStatus)
    case findingsReset
    case findingsAdded([Finding])
    case selection(Set<UUID>)
    case refused(String)
}

public struct RemoteSnapshot: Sendable, Codable, Equatable {
    public var macName: String
    public var status: RemoteStatus
    public var findings: [Finding]
    public var selection: Set<UUID>

    public init(macName: String, status: RemoteStatus, findings: [Finding], selection: Set<UUID>) {
        self.macName = macName
        self.status = status
        self.findings = findings
        self.selection = selection
    }
}

public struct PaneSummary: Sendable, Codable, Equatable {
    public var bytes: Int64
    public var safeBytes: Int64
    public var scanning: Bool
    public var cleanTargetBytes: Int64
    public var cleanFreedBytes: Int64
    public var cleanFinished: Bool
    public var cleaningItem: String?
    public var freedInLastClean: Int64

    public var reviewBytes: Int64 { bytes - safeBytes }

    public init(
        bytes: Int64 = 0,
        safeBytes: Int64 = 0,
        scanning: Bool = false,
        cleanTargetBytes: Int64 = 0,
        cleanFreedBytes: Int64 = 0,
        cleanFinished: Bool = false,
        cleaningItem: String? = nil,
        freedInLastClean: Int64 = 0
    ) {
        self.bytes = bytes
        self.safeBytes = safeBytes
        self.scanning = scanning
        self.cleanTargetBytes = cleanTargetBytes
        self.cleanFreedBytes = cleanFreedBytes
        self.cleanFinished = cleanFinished
        self.cleaningItem = cleaningItem
        self.freedInLastClean = freedInLastClean
    }
}

public struct RemoteStatus: Sendable, Codable, Equatable {
    public enum Phase: String, Sendable, Codable { case idle, scanning, cleaning }

    public struct CleanedItem: Sendable, Codable, Equatable {
        public let name: String
        public let bytes: Int64
        public init(name: String, bytes: Int64) { self.name = name; self.bytes = bytes }
    }

    public var phase: Phase
    public var rulesDone: Int
    public var ruleTotal: Int
    public var failedChecks: Int
    public var lastScan: Date?
    public var diskTotalBytes: Int64?
    public var diskAvailableBytes: Int64?
    public var fullDiskAccessMissing: Bool
    public var cleanMode: CleanMode
    public var panes: [JunkCategory: PaneSummary]
    public var cleanDone: Int
    public var cleanTotal: Int
    public var cleanTargetBytes: Int64
    public var cleanCurrentItem: String?
    public var recentlyCleaned: [CleanedItem]
    public var lastClean: RemoteCleanSummary?

    public init(
        phase: Phase = .idle,
        rulesDone: Int = 0,
        ruleTotal: Int = 0,
        failedChecks: Int = 0,
        lastScan: Date? = nil,
        diskTotalBytes: Int64? = nil,
        diskAvailableBytes: Int64? = nil,
        fullDiskAccessMissing: Bool = false,
        cleanMode: CleanMode = .trash,
        panes: [JunkCategory: PaneSummary] = [:],
        cleanDone: Int = 0,
        cleanTotal: Int = 0,
        cleanTargetBytes: Int64 = 0,
        cleanCurrentItem: String? = nil,
        recentlyCleaned: [CleanedItem] = [],
        lastClean: RemoteCleanSummary? = nil
    ) {
        self.phase = phase
        self.rulesDone = rulesDone
        self.ruleTotal = ruleTotal
        self.failedChecks = failedChecks
        self.lastScan = lastScan
        self.diskTotalBytes = diskTotalBytes
        self.diskAvailableBytes = diskAvailableBytes
        self.fullDiskAccessMissing = fullDiskAccessMissing
        self.cleanMode = cleanMode
        self.panes = panes
        self.cleanDone = cleanDone
        self.cleanTotal = cleanTotal
        self.cleanTargetBytes = cleanTargetBytes
        self.cleanCurrentItem = cleanCurrentItem
        self.recentlyCleaned = recentlyCleaned
        self.lastClean = lastClean
    }
}

public struct RemoteCleanSummary: Sendable, Codable, Equatable {
    public struct Problem: Sendable, Codable, Equatable {
        public let name: String
        public let bytes: Int64
        public let reason: String
        public init(name: String, bytes: Int64, reason: String) { self.name = name; self.bytes = bytes; self.reason = reason }
    }

    public var itemCount: Int
    public var freedBytes: Int64
    public var trashedBytes: Int64
    public var freeBefore: Int64
    public var freeAfter: Int64
    public var skipped: [Problem]
    public var failed: [Problem]

    public var removedCount: Int { itemCount - skipped.count - failed.count }

    public init(itemCount: Int, freedBytes: Int64, trashedBytes: Int64, freeBefore: Int64, freeAfter: Int64, skipped: [Problem], failed: [Problem]) {
        self.itemCount = itemCount
        self.freedBytes = freedBytes
        self.trashedBytes = trashedBytes
        self.freeBefore = freeBefore
        self.freeAfter = freeAfter
        self.skipped = skipped
        self.failed = failed
    }
}
