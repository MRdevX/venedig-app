import Foundation

// macOS has no API to query Full Disk Access; reading a TCC-protected path is the only reliable probe.
public enum FullDiskAccess {
    public enum Status: Sendable { case granted, denied, unknown }

    public static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!

    public static func status(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Status {
        let probes = [
            home.appending(path: "Library/Safari/CloudTabs.db"),
            home.appending(path: "Library/Messages"),
            home.appending(path: "Library/Mail"),
            home.appending(path: ".Trash"),
        ]
        var sawExisting = false
        for p in probes {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: p.path, isDirectory: &isDir) else { continue }
            sawExisting = true
            if isDir.boolValue {
                if (try? FileManager.default.contentsOfDirectory(atPath: p.path)) != nil { return .granted }
            } else if FileManager.default.isReadableFile(atPath: p.path), (try? FileHandle(forReadingFrom: p)) != nil {
                return .granted
            }
        }
        return sawExisting ? .denied : .unknown
    }
}
