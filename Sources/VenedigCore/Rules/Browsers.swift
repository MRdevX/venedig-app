import Foundation

struct Browser: Sendable {
    let bundlePrefix: String
    let process: String
    let title: String
    let cacheDir: String

    func quitMessage(_ processes: ProcessList) -> String? {
        processes.isRunning(process) ? "Quit \(title) first" : nil
    }
}

enum Browsers {
    static let all: [Browser] = [
        Browser(bundlePrefix: "com.google.Chrome", process: "Google Chrome", title: "Chrome", cacheDir: "Google/Chrome"),
        Browser(bundlePrefix: "com.brave.Browser", process: "Brave Browser", title: "Brave", cacheDir: "BraveSoftware/Brave-Browser"),
        Browser(bundlePrefix: "com.microsoft.edgemac", process: "Microsoft Edge", title: "Edge", cacheDir: "Microsoft Edge"),
        Browser(bundlePrefix: "com.vivaldi.Vivaldi", process: "Vivaldi", title: "Vivaldi", cacheDir: "Vivaldi"),
        Browser(bundlePrefix: "company.thebrowser.Browser", process: "Arc", title: "Arc", cacheDir: "company.thebrowser.Browser"),
        Browser(bundlePrefix: "org.chromium.Chromium", process: "Chromium", title: "Chromium", cacheDir: "Chromium"),
        Browser(bundlePrefix: "org.mozilla.firefox", process: "firefox", title: "Firefox", cacheDir: "Firefox/Profiles"),
    ]

    static var cacheFolders: Set<String> {
        Set(all.compactMap { $0.cacheDir.split(separator: "/").first.map(String.init) })
    }

    static func matching(bundleName: String) -> Browser? {
        all.first { bundleName.hasPrefix($0.bundlePrefix) }
    }

    static func matching(cacheDir: String) -> Browser? {
        all.first { $0.cacheDir == cacheDir }
    }
}
