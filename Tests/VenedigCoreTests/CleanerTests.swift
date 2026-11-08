import Foundation
import Testing
import VenedigModel
@testable import VenedigCore

@Suite struct CleanerTests {
    @Test func pathPolicy() {
        let home = URL(fileURLWithPath: "/Users/me")
        #expect(PathPolicy.refusal(for: home, home: home) != nil)
        #expect(PathPolicy.refusal(for: URL(fileURLWithPath: "/"), home: home) != nil)
        #expect(PathPolicy.refusal(for: URL(fileURLWithPath: "/Users/me/Library"), home: home) != nil)
        #expect(PathPolicy.refusal(for: URL(fileURLWithPath: "/Users/me/Documents"), home: home) != nil)
        #expect(PathPolicy.refusal(for: URL(fileURLWithPath: "/System/Library/Caches"), home: home) != nil)
        #expect(PathPolicy.refusal(for: URL(fileURLWithPath: "/Applications/Xcode.app"), home: home) != nil)
        #expect(PathPolicy.refusal(for: URL(fileURLWithPath: "/Users/other/Library/Caches/x"), home: home) != nil)
        #expect(PathPolicy.refusal(for: URL(fileURLWithPath: "/Users/me/Library/Caches/x"), home: home) == nil)
        #expect(PathPolicy.refusal(for: URL(fileURLWithPath: "/private/var/folders/ab/cd/T/node-compile-cache"), home: home) == nil)
        #expect(PathPolicy.refusal(for: URL(fileURLWithPath: "/Users/me/.gradle/caches"), home: home) == nil)
    }

    @Test func dryRunTouchesNothing() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let target = try fx.dir("Library/Caches/com.x.ShipIt")
        try fx.file("Library/Caches/com.x.ShipIt/a", bytes: 1000)
        let findings = try await ElectronUpdaterLeftoversRule().scan(fx.context)
        let cleaner = Cleaner(context: CleanContext(paths: fx.paths, dryRun: true))
        let report = await cleaner.clean(findings, mode: .trash)
        #expect(report.items.count == 1)
        #expect(report.items[0].outcome == .dryRun)
        #expect(FileManager.default.fileExists(atPath: target.path))
        #expect(report.undoLog == nil)
    }

    @Test func permanentDeleteAndUndoLog() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let target = try fx.dir("Library/Caches/com.y.ShipIt")
        try fx.file("Library/Caches/com.y.ShipIt/nested/a", bytes: 1000)
        let findings = try await ElectronUpdaterLeftoversRule().scan(fx.context)
        // fixture home lives under /private/var/folders (NSTemporaryDirectory), which PathPolicy allows
        let cleaner = Cleaner(context: CleanContext(paths: fx.paths, dryRun: false))
        let report = await cleaner.clean(findings, mode: .permanent)
        #expect(report.items[0].outcome == .deleted)
        #expect(!FileManager.default.fileExists(atPath: target.path))
        let entries = Undo.entries(paths: fx.paths)
        #expect(entries.count == 1)
        #expect(entries.first?.trashed == nil)
        #expect(entries.first?.original.path.hasSuffix("home/Library/Caches/com.y.ShipIt") == true)
    }

    @Test func trashAndRestore() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let target = try fx.dir("Library/Caches/com.z.ShipIt")
        try fx.file("Library/Caches/com.z.ShipIt/a", bytes: 1000)
        let findings = try await ElectronUpdaterLeftoversRule().scan(fx.context)
        let cleaner = Cleaner(context: CleanContext(paths: fx.paths, dryRun: false))
        let report = await cleaner.clean(findings, mode: .trash)
        guard case .trashed(let dest) = report.items[0].outcome else {
            Issue.record("expected trashed, got \(report.items[0].outcome)"); return
        }
        #expect(!FileManager.default.fileExists(atPath: target.path))
        #expect(FileManager.default.fileExists(atPath: dest.path))
        let entry = try #require(Undo.entries(paths: fx.paths).first)
        #expect(entry.canRestore)
        try Undo.restore(entry)
        #expect(FileManager.default.fileExists(atPath: target.appending(path: "a").path))
    }

    @Test func preflightSkips() async throws {
        struct AlwaysRefuse: CleanupRule {
            let id: RuleID = "refuse"; let name = "r"; let category = JunkCategory.logsAndTemp; let risk = Risk.safe; let explanation = ""
            func scan(_ ctx: ScanContext) async throws -> [Finding] { [] }
            func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? { "nope" }
        }
        let fx = try Fixture(); defer { fx.remove() }
        let target = try fx.dir("Library/Caches/thing")
        let f = Finding(ruleID: "refuse", category: .logsAndTemp, url: target, bytes: 1, itemCount: 1, lastUsed: nil, name: "t", detail: "", risk: .safe, selectedByDefault: true)
        let cleaner = Cleaner(rules: [AlwaysRefuse()], context: CleanContext(paths: fx.paths, dryRun: false))
        let report = await cleaner.clean([f], mode: .permanent)
        #expect(report.items[0].outcome == .skipped(reason: "nope"))
        #expect(FileManager.default.fileExists(atPath: target.path))
    }
}

extension CleanerTests {
    @Test func eachCleanIsItsOwnUndoSession() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Caches/com.a.ShipIt/a", bytes: 1000)
        try fx.file("Library/Caches/com.b.ShipIt/b", bytes: 1000)
        let findings = try await ElectronUpdaterLeftoversRule().scan(fx.context)
        let cleaner = Cleaner(context: CleanContext(paths: fx.paths, dryRun: false))
        let first = await cleaner.clean([findings[0]], mode: .permanent)
        let second = await cleaner.clean([findings[1]], mode: .permanent)
        let sessions = Undo.sessions(paths: fx.paths)
        #expect(sessions.count == 2)
        #expect(sessions.first?.log == second.undoLog)
        #expect(sessions.last?.log == first.undoLog)
        #expect(sessions.allSatisfy { s in s.entries.allSatisfy { $0.log == s.log } })
    }
}

extension CleanerTests {
    final class TaskBox: @unchecked Sendable { var task: Task<CleanReport, Never>? }
    actor EventLog { var events: [String] = []; func add(_ s: String) { events.append(s) } }

    @Test func stoppedCleanLeavesRemainingItemsNotStarted() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Caches/com.a.ShipIt/a", bytes: 1000)
        try fx.file("Library/Caches/com.b.ShipIt/b", bytes: 1000)
        try fx.file("Library/Caches/com.c.ShipIt/c", bytes: 1000)
        let findings = try await ElectronUpdaterLeftoversRule().scan(fx.context)
        let cleaner = Cleaner(context: CleanContext(paths: fx.paths, dryRun: true))
        let box = TaskBox()
        box.task = Task {
            await cleaner.clean(findings, mode: .trash) { event in
                if case .finished = event { box.task?.cancel() }
            }
        }
        let report = await box.task!.value
        #expect(report.items.count == 3)
        #expect(report.items[0].outcome == .dryRun)
        #expect(report.items[1].outcome == .notStarted)
        #expect(report.items[2].outcome == .notStarted)
        #expect(report.wasStopped)
        #expect(report.skipped.isEmpty)
        #expect(report.removed.isEmpty)
        #expect(report.attempted.count == 1)
    }

    @Test func progressEventsArriveInOrder() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Caches/com.a.ShipIt/a", bytes: 1000)
        try fx.file("Library/Caches/com.b.ShipIt/b", bytes: 1000)
        let findings = try await ElectronUpdaterLeftoversRule().scan(fx.context)
        let cleaner = Cleaner(context: CleanContext(paths: fx.paths, dryRun: true))
        let log = EventLog()
        _ = await cleaner.clean(findings, mode: .trash) { event in
            switch event {
            case .starting(let f): await log.add("start \(f.name)")
            case .finished(let r): await log.add("done \(r.finding.name)")
            }
        }
        #expect(await log.events == ["start com.a", "done com.a", "start com.b", "done com.b"])
    }
}
