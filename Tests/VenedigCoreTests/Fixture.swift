import Foundation
@testable import VenedigCore

struct Fixture {
    let root: URL
    let home: URL
    let tmp: URL
    let systemTmp: URL
    let applications: URL
    let develop: URL

    init() throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory()).resolvingSymlinksInPath().appending(path: "venedig-test-\(UUID().uuidString)", directoryHint: .isDirectory)
        home = root.appending(path: "home", directoryHint: .isDirectory)
        tmp = root.appending(path: "var/folders/ab/xyz/T", directoryHint: .isDirectory)
        systemTmp = root.appending(path: "tmp", directoryHint: .isDirectory)
        applications = root.appending(path: "Applications", directoryHint: .isDirectory)
        develop = home.appending(path: "Develop", directoryHint: .isDirectory)
        for d in [home, tmp, systemTmp, applications, develop] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
    }

    var paths: Paths { Paths(home: home, tmpDir: tmp, projectRoots: [develop], systemTmp: systemTmp, applicationFolders: [applications]) }
    var context: ScanContext { ScanContext(paths: paths) }

    func context(daysFromNow days: Int) -> ScanContext {
        ScanContext(paths: paths, now: Date().addingTimeInterval(Double(days) * 86_400))
    }

    @discardableResult
    func dir(_ rel: String, under base: URL? = nil) throws -> URL {
        let u = (base ?? home).appending(path: rel, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    @discardableResult
    func file(_ rel: String, under base: URL? = nil, bytes: Int = 4096, content: String? = nil) throws -> URL {
        let u = (base ?? home).appending(path: rel)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = content.map { Data($0.utf8) } ?? Data(repeating: 0x41, count: bytes)
        try data.write(to: u)
        return u
    }

    @discardableResult
    func app(_ name: String, bundleID: String) throws -> URL {
        let plist = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": bundleID, "CFBundleName": name, "CFBundleExecutable": name], format: .xml, options: 0)
        try file("\(name).app/Contents/Info.plist", under: applications, content: String(decoding: plist, as: UTF8.self))
        return applications.appending(path: "\(name).app", directoryHint: .isDirectory)
    }

    func touch(_ url: URL, daysAgo: Int) throws {
        let date = Date().addingTimeInterval(-Double(daysAgo) * 86_400)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
    }

    func remove() { try? FileManager.default.removeItem(at: root) }
}
