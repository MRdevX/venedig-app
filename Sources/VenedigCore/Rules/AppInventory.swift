import Foundation

public struct InstalledApp: Sendable, Hashable {
    public let bundleID: String
    public let name: String
    public let executable: String?
    public let url: URL
}

public struct AppInventory: Sendable {
    public let apps: [InstalledApp]
    private let vendors: Set<String>

    static let systemApplications = URL(fileURLWithPath: "/System/Applications", isDirectory: true)
    static let topLevelDomains: Set<String> = [
        "com", "org", "net", "io", "dev", "app", "co", "me", "de", "fr", "uk", "jp", "ru", "cn", "nl",
        "se", "ch", "at", "it", "es", "us", "ca", "au", "tv", "info", "biz", "sh", "ai", "so", "im", "xyz", "pro", "cc", "ly", "to",
    ]
    static let systemVendors: Set<String> = ["com.apple", "org.cups"]
    static let itemSuffixes = [".plist", ".savedState", ".binarycookies"]

    public init(paths: Paths) {
        self.init(apps: (paths.applicationFolders + [Self.systemApplications]).flatMap(Self.bundles(in:)).compactMap(Self.app(at:)))
    }

    public init(apps: [InstalledApp]) {
        self.apps = apps
        vendors = Set(apps.compactMap { Self.vendor(of: $0.bundleID.lowercased()) })
    }

    public func owner(ofLibraryItem name: String) -> InstalledApp? {
        guard let id = Self.bundleID(inLibraryItem: name)?.lowercased() else { return nil }
        return apps.first { Self.related(id, $0.bundleID.lowercased()) }
    }

    public func isOrphan(_ name: String) -> Bool {
        guard let id = Self.bundleID(inLibraryItem: name)?.lowercased(), let vendor = Self.vendor(of: id) else { return false }
        return !Self.systemVendors.contains(vendor) && !vendors.contains(vendor)
    }

    public static func bundleID(inLibraryItem name: String) -> String? {
        var id = name
        if let suffix = itemSuffixes.first(where: { id.hasSuffix($0) }) { id = String(id.dropLast(suffix.count)) }
        var parts = id.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        if let first = parts.first, isTeamID(first) { parts.removeFirst() }
        if parts.first == "group" { parts.removeFirst() }
        guard parts.count >= 3, topLevelDomains.contains(parts[0]), parts.allSatisfy({ !$0.isEmpty }) else { return nil }
        return parts.joined(separator: ".")
    }

    static func isTeamID(_ s: String) -> Bool {
        s.count == 10 && s.allSatisfy { $0.isNumber || ($0.isUppercase && $0.isASCII) }
    }

    static func vendor(of id: String) -> String? {
        let parts = id.split(separator: ".")
        return parts.count >= 2 ? "\(parts[0]).\(parts[1])" : nil
    }

    static func related(_ item: String, _ app: String) -> Bool {
        item == app || item.hasPrefix(app + ".") || app.hasPrefix(item + ".")
    }

    static func bundles(in folder: URL) -> [URL] {
        let fm = FileManager.default
        let children = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return children.flatMap { child -> [URL] in
            if child.pathExtension == "app" { return [child] }
            let nested = (try? fm.contentsOfDirectory(at: child, includingPropertiesForKeys: nil)) ?? []
            return nested.filter { $0.pathExtension == "app" }
        }
    }

    static func app(at url: URL) -> InstalledApp? {
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return nil }
        let info = bundle.infoDictionary ?? [:]
        let name = info["CFBundleDisplayName"] as? String ?? info["CFBundleName"] as? String ?? url.deletingPathExtension().lastPathComponent
        return InstalledApp(bundleID: id, name: name, executable: info["CFBundleExecutable"] as? String, url: url)
    }
}
