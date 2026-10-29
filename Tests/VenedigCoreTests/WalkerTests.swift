import Foundation
import Testing
@testable import VenedigCore

@Suite struct WalkerTests {
    @Test func sizeMatchesDu() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let tree = try fx.dir("tree")
        for i in 0..<50 { try fx.file("tree/a/f\(i).bin", bytes: 10_000 + i * 100) }
        for i in 0..<20 { try fx.file("tree/b/c/d/f\(i).bin", bytes: 1_000_000) }
        try fx.file("tree/empty.bin", bytes: 0)

        let size = try await DirectoryWalker().size(of: tree)
        #expect(size.fileCount == 71)
        #expect(size.directoryCount == 5)

        let du = try await Shell().check(["/usr/bin/du", "-sk", tree.path])
        let duKB = Int64(du.output.split(separator: "\t").first.map(String.init) ?? "0") ?? 0
        #expect(size.bytes == duKB * 1024, "walker \(size.bytes) vs du \(duKB * 1024)")
    }

    @Test func hardLinksCountedOnce() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let tree = try fx.dir("links")
        let a = try fx.file("links/a.bin", bytes: 500_000)
        try FileManager.default.linkItem(at: a, to: tree.appending(path: "b.bin"))
        let size = try await DirectoryWalker().size(of: tree)
        #expect(size.fileCount == 1)
        #expect(size.bytes < 600_000)
    }

    @Test func singleFileAndMissingPath() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let f = try fx.file("one.bin", bytes: 8192)
        let size = try await DirectoryWalker().size(of: f)
        #expect(size.fileCount == 1 && size.bytes >= 8192)
        await #expect(throws: (any Error).self) { try await DirectoryWalker().size(of: fx.home.appending(path: "nope")) }
    }

    @Test func cancellationStopsWalk() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        for i in 0..<3000 { try fx.file("big/\(i / 100)/f\(i).bin", bytes: 16) }
        let task = Task { try await DirectoryWalker().size(of: fx.home.appending(path: "big")) }
        task.cancel()
        let result = await task.result
        // Either finished before the cancel landed, or threw WalkCancelled: both acceptable, never a hang.
        if case .failure(let e) = result { #expect(e is DirectoryWalker.WalkCancelled) }
    }
}
