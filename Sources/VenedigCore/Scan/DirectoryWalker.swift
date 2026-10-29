import Darwin
import Foundation
import Synchronization

public struct DirectorySize: Sendable, Hashable {
    public var bytes: Int64
    public var fileCount: Int
    public var directoryCount: Int
    public var newestModification: Date?
    public static let zero = DirectorySize(bytes: 0, fileCount: 0, directoryCount: 0, newestModification: nil)
}

// st_blocks rather than st_size: allocated space is what a removal frees (sparse files, APFS clones).
public struct DirectoryWalker: Sendable {
    public var pruneRoots: Set<String>
    private let queue = DispatchQueue(label: "venedig.walker", qos: .userInitiated, attributes: .concurrent)

    public init(pruneRoots: Set<String> = ["/System", "/Volumes", "/dev", "/private/var/vm", "/Network", "/cores"]) {
        self.pruneRoots = pruneRoots
    }

    public func size(of url: URL) async throws -> DirectorySize {
        let cancelled = CancelFlag()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<DirectorySize, any Error>) in
                queue.async {
                    do {
                        cont.resume(returning: try Self.walk(url.path, prune: pruneRoots, cancelled: cancelled))
                    } catch {
                        cont.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            cancelled.set()
        }
    }

    public func sizes(ofChildren url: URL) async throws -> [(URL, DirectorySize)] {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey]) else { return [] }
        var out: [(URL, DirectorySize)] = []
        for child in children {
            out.append((child, try await size(of: child)))
        }
        return out
    }

    public struct WalkCancelled: Error {}

    private static func walk(_ path: String, prune: Set<String>, cancelled: CancelFlag) throws -> DirectorySize {
        var total = DirectorySize.zero
        var seenLinks = Set<InodeKey>()

        var st = stat()
        guard lstat(path, &st) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [NSFilePathErrorKey: path])
        }
        if (st.st_mode & S_IFMT) != S_IFDIR {
            total.bytes = Int64(st.st_blocks) * 512
            total.fileCount = 1
            total.newestModification = Date(timeIntervalSince1970: TimeInterval(st.st_mtimespec.tv_sec))
            return total
        }

        let cPath = strdup(path)
        defer { free(cPath) }
        var argv: [UnsafeMutablePointer<CChar>?] = [cPath, nil]
        guard let handle = fts_open(&argv, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [NSFilePathErrorKey: path])
        }
        defer { fts_close(handle) }

        var counter = 0
        while let ent = fts_read(handle) {
            counter &+= 1
            if counter & 1023 == 0, cancelled.isSet { throw WalkCancelled() }

            let info = Int32(ent.pointee.fts_info)
            switch info {
            case FTS_D:
                let p = String(cString: ent.pointee.fts_path)
                if prune.contains(p) {
                    fts_set(handle, ent, FTS_SKIP)
                    continue
                }
                if let s = ent.pointee.fts_statp?.pointee {
                    total.bytes += Int64(s.st_blocks) * 512
                    total.directoryCount += 1
                    bumpMtime(&total, s)
                }
            case FTS_DP, FTS_DC, FTS_DNR, FTS_ERR, FTS_NS:
                continue
            default:
                guard let s = ent.pointee.fts_statp?.pointee else { continue }
                if s.st_nlink > 1 {
                    let key = InodeKey(dev: s.st_dev, ino: s.st_ino)
                    if !seenLinks.insert(key).inserted { continue }
                }
                total.bytes += Int64(s.st_blocks) * 512
                total.fileCount += 1
                bumpMtime(&total, s)
            }
        }
        return total
    }

    private static func bumpMtime(_ total: inout DirectorySize, _ s: stat) {
        let m = Date(timeIntervalSince1970: TimeInterval(s.st_mtimespec.tv_sec))
        if total.newestModification.map({ m > $0 }) ?? true { total.newestModification = m }
    }

    private struct InodeKey: Hashable { let dev: dev_t; let ino: ino_t }
}

final class CancelFlag: Sendable {
    private let flag = Atomic<Bool>(false)
    func set() { flag.store(true, ordering: .relaxed) }
    var isSet: Bool { flag.load(ordering: .relaxed) }
}
