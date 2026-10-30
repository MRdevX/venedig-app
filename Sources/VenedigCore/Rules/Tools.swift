import Foundation

enum Tools {
    static func locate(_ name: String, in ctx: ScanContext) -> String? {
        ["/opt/homebrew/bin", "/usr/local/bin", ctx.paths.home.appending(path: ".docker/bin").path]
            .map { "\($0)/\(name)" }
            .first { ctx.fileManager.isExecutableFile(atPath: $0) }
    }
}
