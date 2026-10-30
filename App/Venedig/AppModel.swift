import AppKit
import Foundation
import Observation
import VenedigCore

struct AppAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

struct SelectedGroup: Identifiable {
    let rule: any CleanupRule
    let findings: [Finding]
    var id: RuleID { rule.id }
    var bytes: Int64 { findings.reduce(0) { $0 + $1.bytes } }
    var risk: Risk { findings.map(\.risk).max() ?? .safe }
}

@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable { case idle, scanning, cleaning }

    var phase: Phase = .idle
    var findings: [Finding] = []
    var selected: Set<Finding.ID> = []
    var activeRules: Set<RuleID> = []
    var finishedRules: Set<RuleID> = []
    var errors: [RuleError] = []
    var lastScan: Date?
    var scanDuration: TimeInterval?
    var freedSinceScan: Int64 = 0

    var selectedCategory: JunkCategory? {
        didSet { highlighted = [] }
    }
    var highlighted: Set<Finding.ID> = []
    var searchText = ""
    var riskFilter: Risk?
    var selectedOnly = false
    var cleanMode: CleanMode {
        didSet { UserDefaults.standard.set(cleanMode.rawValue, forKey: "cleanMode") }
    }
    var scanAtLaunch: Bool {
        didSet { UserDefaults.standard.set(scanAtLaunch, forKey: "scanAtLaunch") }
    }
    var disabledRules: Set<RuleID> {
        didSet { UserDefaults.standard.set(disabledRules.map(\.rawValue).sorted(), forKey: "disabledRules") }
    }
    var showCleanSheet = false
    var showUndo = false
    var showFDASheet = false
    var fdaDismissed = false

    var alert: AppAlert?

    var cleanTotal = 0
    var cleanDone = 0
    var cleanCurrent: String?
    var lastClean: CleanReport?

    var volume: VolumeInfo?
    var fdaStatus: FullDiskAccess.Status = .unknown

    var excludedPaths: Set<String> {
        didSet { UserDefaults.standard.set(Array(excludedPaths).sorted(), forKey: "excludedPaths") }
    }
    var projectRoots: [String] {
        didSet { UserDefaults.standard.set(projectRoots, forKey: "projectRoots") }
    }

    private var scanTask: Task<Void, Never>?
    private var cleanTask: Task<Void, Never>?

    init() {
        let defaults = UserDefaults.standard
        cleanMode = defaults.string(forKey: "cleanMode").flatMap(CleanMode.init(rawValue:)) ?? .trash
        scanAtLaunch = defaults.object(forKey: "scanAtLaunch") as? Bool ?? true
        disabledRules = Set((defaults.stringArray(forKey: "disabledRules") ?? []).map(RuleID.init(rawValue:)))
        excludedPaths = Set(UserDefaults.standard.stringArray(forKey: "excludedPaths") ?? [])
        projectRoots = UserDefaults.standard.stringArray(forKey: "projectRoots")
            ?? [FileManager.default.homeDirectoryForCurrentUser.appending(path: "Develop").path]
    }

    var paths: Paths {
        Paths.current(projectRoots: projectRoots.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true) })
    }

    func start() {
        refreshStatus()
        if fdaStatus == .denied, !fdaDismissed {
            showFDASheet = true
        } else if scanAtLaunch {
            scan()
        }
    }

    func refreshStatus() {
        volume = try? VolumeInfo.current()
        fdaStatus = FullDiskAccess.status()
        if fdaStatus == .granted { showFDASheet = false }
    }

    func openFullDiskAccessSettings() {
        NSWorkspace.shared.open(FullDiskAccess.settingsURL)
    }

    func scan() {
        guard phase == .idle else { return }
        phase = .scanning
        findings = []
        selected = []
        activeRules = []
        finishedRules = []
        errors = []
        scanDuration = nil
        freedSinceScan = 0
        refreshStatus()
        let scanner = Scanner(context: ScanContext(paths: paths))
        let ruleIDs = enabledRuleIDs
        let started = Date()
        scanTask = Task { [weak self] in
            for await event in scanner.events(ruleIDs: ruleIDs) {
                guard let self, !Task.isCancelled else { break }
                switch event {
                case .ruleStarted(let id):
                    activeRules.insert(id)
                case .finding(let f):
                    guard !excludedPaths.contains(f.url.path) else { continue }
                    findings.append(f)
                    if f.selectedByDefault { selected.insert(f.id) }
                case .ruleFinished(let id, _, _):
                    activeRules.remove(id); finishedRules.insert(id)
                case .ruleFailed(let e):
                    activeRules.remove(e.ruleID); finishedRules.insert(e.ruleID); errors.append(e)
                case .finished(let report):
                    scanDuration = report.duration
                }
            }
            guard let self, !Task.isCancelled else { return }
            findings.sort { $0.bytes > $1.bytes }
            lastScan = Date()
            scanDuration = scanDuration ?? Date().timeIntervalSince(started)
            phase = .idle
            scanTask = nil
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        activeRules = []
        phase = .idle
    }

    var failedRules: Set<RuleID> { Set(errors.map(\.ruleID)) }
    func error(for id: RuleID) -> RuleError? { errors.first { $0.ruleID == id } }
    var errorsSuggestFullDiskAccess: Bool { errors.contains(where: \.looksLikePermissionDenied) }

    var enabledRuleIDs: Set<RuleID> { Set(RuleCatalog.all.map(\.id)).subtracting(disabledRules) }
    func rules(in category: JunkCategory) -> [any CleanupRule] { RuleCatalog.rules(in: category).filter { !disabledRules.contains($0.id) } }
    func isEnabled(_ id: RuleID) -> Bool { !disabledRules.contains(id) }
    func setEnabled(_ id: RuleID, _ on: Bool) {
        if on { disabledRules.remove(id) } else { disabledRules.insert(id) }
    }

    var ruleTotal: Int { enabledRuleIDs.count }
    var rulesDone: Int { finishedRules.count }
    var hasScanned: Bool { lastScan != nil }

    func findings(in category: JunkCategory?) -> [Finding] {
        guard let category else { return findings }
        return findings.filter { $0.category == category }
    }

    var isFiltering: Bool { !searchText.isEmpty || riskFilter != nil || selectedOnly }

    func clearFilters() {
        searchText = ""
        riskFilter = nil
        selectedOnly = false
    }

    func visibleFindings(in category: JunkCategory?) -> [Finding] {
        findings(in: category).filter { f in
            (searchText.isEmpty || f.name.localizedCaseInsensitiveContains(searchText) || f.detail.localizedCaseInsensitiveContains(searchText) || f.url.path.localizedCaseInsensitiveContains(searchText))
                && (riskFilter == nil || f.risk == riskFilter)
                && (!selectedOnly || selected.contains(f.id))
        }
    }

    func bytes(in category: JunkCategory?) -> Int64 {
        findings(in: category).reduce(0) { $0 + $1.bytes }
    }

    var selectedFindings: [Finding] { findings.filter { selected.contains($0.id) } }
    var selectedBytes: Int64 { selectedFindings.reduce(0) { $0 + $1.bytes } }

    func selectedBytes(in category: JunkCategory) -> Int64 {
        findings(in: category).filter { selected.contains($0.id) }.reduce(0) { $0 + $1.bytes }
    }

    func isCategoryScanning(_ category: JunkCategory) -> Bool {
        RuleCatalog.rules(in: category).contains { activeRules.contains($0.id) }
    }

    func isSelected(_ id: Finding.ID) -> Bool { selected.contains(id) }

    func setSelected(_ id: Finding.ID, _ on: Bool) {
        if on { selected.insert(id) } else { selected.remove(id) }
    }

    func toggleSelection(_ ids: Set<Finding.ID>) {
        guard !ids.isEmpty else { return }
        let allOn = ids.allSatisfy(selected.contains)
        for id in ids { setSelected(id, !allOn) }
    }

    func selectAllSafe(in category: JunkCategory?) {
        for f in visibleFindings(in: category) where f.risk != .destructive { selected.insert(f.id) }
    }

    func selectRecommended(in category: JunkCategory?) {
        for f in visibleFindings(in: category) { setSelected(f.id, f.selectedByDefault) }
    }

    func deselectAll(in category: JunkCategory?) {
        for f in visibleFindings(in: category) { selected.remove(f.id) }
    }

    func exclude(_ f: Finding) {
        excludedPaths.insert(f.url.path)
        findings.removeAll { $0.id == f.id }
        selected.remove(f.id)
    }

    func reveal(_ f: Finding) {
        NSWorkspace.shared.activateFileViewerSelecting([f.url])
    }

    func revealHighlighted() {
        let urls = findings.filter { highlighted.contains($0.id) }.map(\.url)
        if !urls.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(urls) }
    }

    var canClean: Bool { !selectedFindings.isEmpty && phase == .idle }

    var selectedByRule: [SelectedGroup] {
        Dictionary(grouping: selectedFindings, by: \.ruleID)
            .compactMap { id, fs in RuleCatalog.rule(id).map { SelectedGroup(rule: $0, findings: fs.sorted { $0.bytes > $1.bytes }) } }
            .sorted { $0.risk != $1.risk ? $0.risk > $1.risk : $0.bytes > $1.bytes }
    }

    var selectedCommandCount: Int { selectedFindings.filter { if case .command = $0.action { true } else { false } }.count }

    func clean() {
        let targets = selectedFindings
        guard !targets.isEmpty, phase == .idle else { return }
        phase = .cleaning
        cleanTotal = targets.count
        cleanDone = 0
        cleanCurrent = nil
        lastClean = nil
        let cleaner = Cleaner(context: CleanContext(paths: paths, dryRun: false))
        let mode = cleanMode
        cleanTask = Task { [weak self] in
            guard let self else { return }
            let report = await cleaner.clean(targets, mode: mode) { event in
                await self.handleCleanEvent(event)
            }
            lastClean = report
            freedSinceScan += report.freedBytes
            let removed = Set(report.items.filter { $0.freedBytes > 0 }.map(\.finding.id))
            findings.removeAll { removed.contains($0.id) }
            selected.subtract(removed)
            refreshStatus()
            phase = .idle
            cleanTask = nil
        }
    }

    func cancelClean() {
        cleanTask?.cancel()
    }

    private func handleCleanEvent(_ event: CleanEvent) {
        switch event {
        case .starting(let f): cleanCurrent = f.name
        case .finished: cleanDone += 1
        }
    }

    @discardableResult
    func restore(_ entries: [UndoEntry]) -> [UndoEntry] {
        var restored: [UndoEntry] = []
        var failures: [String] = []
        for e in entries where e.canRestore {
            do { try Undo.restore(e); restored.append(e) } catch { failures.append("\(e.name): \(error.localizedDescription)") }
        }
        if !failures.isEmpty {
            alert = AppAlert(title: "Some items could not be restored", message: failures.joined(separator: "\n"))
        }
        refreshStatus()
        return restored
    }

    func undoLastClean() {
        guard let report = lastClean, let log = report.undoLog,
              let session = Undo.sessions(paths: paths).first(where: { $0.log == log }) else { return }
        let restoredPaths = Set(restore(session.entries).map(\.original.path))
        for item in report.items where restoredPaths.contains(item.finding.url.path) {
            findings.append(item.finding)
            if item.finding.selectedByDefault { selected.insert(item.finding.id) }
            freedSinceScan -= item.finding.bytes
        }
        findings.sort { $0.bytes > $1.bytes }
        lastClean = nil
    }

    func showTrash() {
        let trash = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".Trash")
        NSWorkspace.shared.open(trash)
    }

    func emptyTrash() {
        let script = NSAppleScript(source: "tell application \"Finder\" to empty trash")
        var error: NSDictionary?
        script?.executeAndReturnError(&error)
        if let error {
            alert = AppAlert(title: "Could not empty the Trash", message: error[NSAppleScript.errorMessage] as? String ?? "Finder did not respond.")
        }
        refreshStatus()
    }
}

private extension RuleError {
    var looksLikePermissionDenied: Bool {
        let m = message.lowercased()
        return m.contains("permission") || m.contains("not permitted") || m.contains("eperm") || m.contains("eacces")
    }
}
