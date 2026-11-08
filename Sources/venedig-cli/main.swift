import ArgumentParser
import Foundation
import VenedigCore
import VenedigModel

@main
struct Venedig: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "venedig",
        abstract: "Find and clean junk on this Mac.",
        subcommands: [Scan.self, Clean.self, Rules.self, Status.self, UndoCommand.self],
        defaultSubcommand: Scan.self
    )
}

struct CommonOptions: ParsableArguments {
    @Option(name: .long, help: "Project root to search for worktrees and build artifacts. Repeatable. Default: ~/Develop")
    var root: [String] = []

    var paths: Paths {
        let roots = root.isEmpty ? nil : root.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true) }
        return Paths.current(projectRoots: roots)
    }
}

struct Scan: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Scan for junk and print a report.")

    @OptionGroup var common: CommonOptions
    @Option(name: .long, help: "Only run these rule IDs (comma-separated).") var rule: String?
    @Flag(name: .long, help: "Print findings as JSON.") var json = false
    @Flag(name: .long, help: "Show every finding, not just preselected ones.") var all = false

    mutating func run() async throws {
        let ids = rule.map { Set($0.split(separator: ",").map { RuleID(String($0)) }) }
        let scanner = Scanner(context: ScanContext(paths: common.paths))
        var report: ScanReport?
        for await event in scanner.events(ruleIDs: ids) {
            switch event {
            case .ruleStarted(let id): if !json { FileHandle.standardError.write("  scanning \(id)…\n".data(using: .utf8)!) }
            case .ruleFailed(let e): FileHandle.standardError.write("  ! \(e)\n".data(using: .utf8)!)
            case .finished(let r): report = r
            default: break
            }
        }
        guard let report else { return }
        if json {
            let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]; enc.dateEncodingStrategy = .iso8601
            print(String(decoding: try enc.encode(report.findings), as: UTF8.self))
            return
        }
        print()
        for cat in JunkCategory.allCases {
            let fs = report.findings(in: cat).filter { all || $0.selectedByDefault || $0.bytes > 500_000_000 }
            guard !fs.isEmpty else { continue }
            let total = report.findings(in: cat).reduce(0) { $0 + $1.bytes }
            print("\(cat.title)  [\(ByteFormat.string(total))]")
            for f in fs {
                let mark = f.selectedByDefault ? "✓" : " "
                let risk = f.risk == .safe ? "" : " (\(f.risk.rawValue))"
                print("  \(mark) \(ByteFormat.string(f.bytes).padding(toLength: 10, withPad: " ", startingAt: 0)) \(f.name)\(risk)  — \(f.detail)")
            }
            print()
        }
        print("Total junk: \(ByteFormat.string(report.totalBytes))   preselected: \(ByteFormat.string(report.selectedBytes))   scan took \(String(format: "%.1f", report.duration))s")
        if let v = try? VolumeInfo.current() {
            print("Free now: \(ByteFormat.string(v.availableBytes)) of \(ByteFormat.string(v.totalBytes))")
        }
    }
}

struct Clean: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Remove preselected findings (dry run unless --yes).")

    @OptionGroup var common: CommonOptions
    @Option(name: .long, help: "Only these rule IDs (comma-separated).") var rule: String?
    @Flag(name: .long, help: "Actually remove. Without it, only prints what would happen.") var yes = false
    @Flag(name: .long, help: "Delete permanently instead of moving to Trash.") var permanent = false
    @Flag(name: .long, help: "Include findings that are not preselected.") var all = false

    mutating func run() async throws {
        let ids = rule.map { Set($0.split(separator: ",").map { RuleID(String($0)) }) }
        let scanner = Scanner(context: ScanContext(paths: common.paths))
        let report = await scanner.scan(ruleIDs: ids)
        let targets = report.findings.filter { all || $0.selectedByDefault }
        guard !targets.isEmpty else { print("Nothing to clean."); return }

        let cleaner = Cleaner(context: CleanContext(paths: common.paths, dryRun: !yes))
        let result = await cleaner.clean(targets, mode: permanent ? .permanent : .trash) { event in
            if case .finished(let r) = event {
                let verb: String
                switch r.outcome {
                case .dryRun: verb = "would remove"
                case .trashed: verb = "trashed"
                case .deleted: verb = "deleted"
                case .commandRan: verb = "removed via command"
                case .skipped(let why): verb = "SKIPPED (\(why))"
                case .failed(let why): verb = "FAILED (\(why))"
                case .notStarted: verb = "not started"
                }
                print("  \(verb.padding(toLength: 22, withPad: " ", startingAt: 0)) \(ByteFormat.string(r.finding.bytes).padding(toLength: 10, withPad: " ", startingAt: 0)) \(r.finding.name)")
            }
        }
        print()
        if yes {
            print("Freed \(ByteFormat.string(result.freedBytes)) (\(ByteFormat.string(result.trashedBytes)) now in Trash). Free space: \(ByteFormat.string(result.freeBefore)) → \(ByteFormat.string(result.freeAfter))")
            if let log = result.undoLog { print("Undo log: \(log.path)") }
        } else {
            print("Dry run: \(ByteFormat.string(targets.reduce(0) { $0 + $1.bytes })) across \(targets.count) items. Re-run with --yes to remove.")
        }
        if !result.skipped.isEmpty { print("\(result.skipped.count) skipped.") }
        if result.wasStopped { print("Stopped before \(result.notStarted.count) items.") }
        if !result.failed.isEmpty { print("\(result.failed.count) failed."); throw ExitCode(1) }
    }
}

struct Rules: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List available rules.")
    func run() {
        for r in RuleCatalog.all {
            print("\(r.id.rawValue.padding(toLength: 28, withPad: " ", startingAt: 0)) \(r.category.title.padding(toLength: 24, withPad: " ", startingAt: 0)) \(r.risk.rawValue.padding(toLength: 8, withPad: " ", startingAt: 0)) \(r.name)")
        }
    }
}

struct Status: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show disk and permission status.")
    func run() throws {
        let v = try VolumeInfo.current()
        print("Volume: \(v.url.path)")
        print("Total: \(ByteFormat.string(v.totalBytes))  Available: \(ByteFormat.string(v.availableBytes))  Strictly free: \(ByteFormat.string(v.freeBytes))  Purgeable: \(ByteFormat.string(v.purgeableBytes))")
        print("Full Disk Access: \(FullDiskAccess.status())")
    }
}

struct UndoCommand: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "undo", abstract: "List or restore items from previous cleans.")
    @Flag(name: .long, help: "Restore every entry that is still in the Trash.") var restoreAll = false

    func run() throws {
        let entries = Undo.entries()
        guard !entries.isEmpty else { print("No undo history."); return }
        for e in entries {
            let state = e.trashed == nil ? "permanently deleted" : (e.canRestore ? "in Trash" : "gone from Trash")
            print("\(e.date.formatted(date: .abbreviated, time: .shortened))  \(ByteFormat.string(e.bytes).padding(toLength: 10, withPad: " ", startingAt: 0)) \(e.name)  [\(state)]")
            if restoreAll, e.canRestore {
                try Undo.restore(e)
                print("    restored to \(e.original.path)")
            }
        }
    }
}
