import AppKit
import Foundation
import Observation
import VenedigCore
import VenedigModel
import VenedigRemote

struct AppAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

struct TrashError: Error {
    static let automationDenied = -1743

    let code: Int?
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
    var scanWasStopped = false
    private var scannedRules: Set<RuleID> = []
    private var scannedRoots: [String] = []
    var scanDuration: TimeInterval?
    var freedSinceScan: Int64 = 0

    var selectedCategory: JunkCategory? {
        didSet { searchText = ""; riskFilter = nil }
    }
    var searchText = ""
    var riskFilter: Risk?
    var order: FindingOrder {
        didSet {
            UserDefaults.standard.set(order.key.rawValue, forKey: "sortKey")
            UserDefaults.standard.set(order.order == .forward, forKey: "sortForward")
        }
    }
    var groupByRule: Bool {
        didSet { UserDefaults.standard.set(groupByRule, forKey: "groupByRule") }
    }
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
    private(set) var notice: String?
    private var noticeTask: Task<Void, Never>?

    var cleanTotal = 0
    var cleanDone = 0
    var cleanCurrent: Finding?
    var cleanTargetBytes: Int64 = 0
    var cleanTargetBytesByCategory: [JunkCategory: Int64] = [:]
    var cleanFreedBytesByCategory: [JunkCategory: Int64] = [:]
    var finishedCategories: Set<JunkCategory> = []
    var recentlyCleaned: [CleanItemResult] = []
    var lastClean: CleanReport?
    var trashEmptied = false

    enum Screen { case overview, choose(JunkCategory), cleaning, done(CleanReport) }

    var screen: Screen {
        if let lastClean { return .done(lastClean) }
        if phase == .cleaning { return .cleaning }
        if let selectedCategory { return .choose(selectedCategory) }
        return .overview
    }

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
        let sortKey = defaults.string(forKey: "sortKey").flatMap(FindingOrder.Key.init(rawValue:)) ?? .size
        let sortForward = defaults.object(forKey: "sortForward") as? Bool
        order = FindingOrder(sortKey, order: sortForward.map { $0 ? .forward : .reverse })
        groupByRule = defaults.bool(forKey: "groupByRule")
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
        scanWasStopped = false
        refreshStatus()
        let scanner = Scanner(context: ScanContext(paths: paths))
        let ruleIDs = enabledRuleIDs
        scannedRules = ruleIDs
        scannedRoots = projectRoots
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
        findings.sort { $0.bytes > $1.bytes }
        if !finishedRules.isEmpty {
            lastScan = Date()
            scanWasStopped = true
        }
        phase = .idle
    }

    var failedRules: Set<RuleID> { Set(errors.map(\.ruleID)) }
    func error(for id: RuleID) -> RuleError? { errors.first { $0.ruleID == id } }
    var errorsSuggestFullDiskAccess: Bool { errors.contains(where: \.looksLikePermissionDenied) }

    var enabledRuleIDs: Set<RuleID> { Set(RuleCatalog.all.map(\.id)).subtracting(disabledRules) }
    func rules(in category: JunkCategory) -> [any CleanupRule] { RuleCatalog.rules(in: category).filter { !disabledRules.contains($0.id) } }
    func isEnabled(_ id: RuleID) -> Bool { !disabledRules.contains(id) }
    func setEnabled(_ id: RuleID, _ on: Bool) {
        if on {
            disabledRules.remove(id)
        } else {
            disabledRules.insert(id)
            for f in findings where f.ruleID == id { selected.remove(f.id) }
        }
    }

    var settingsChangedSinceScan: Bool {
        hasScanned && (scannedRules != enabledRuleIDs || scannedRoots != projectRoots)
    }

    var ruleTotal: Int { enabledRuleIDs.count }
    var rulesDone: Int { finishedRules.count }
    var hasScanned: Bool { lastScan != nil }

    func findings(in category: JunkCategory?) -> [Finding] {
        guard let category else { return findings }
        return findings.filter { $0.category == category }
    }

    func visibleFindings(in category: JunkCategory?) -> [Finding] {
        findings(in: category)
            .filter { $0.matches(searchText) && (riskFilter == nil || $0.risk == riskFilter) }
            .sorted(using: order)
    }

    func bytes(in category: JunkCategory?) -> Int64 {
        findings(in: category).reduce(0) { $0 + $1.bytes }
    }

    func safeBytes(in category: JunkCategory?) -> Int64 {
        findings(in: category).filter(\.selectedByDefault).reduce(0) { $0 + $1.bytes }
    }

    func reviewBytes(in category: JunkCategory?) -> Int64 {
        findings(in: category).filter { !$0.selectedByDefault }.reduce(0) { $0 + $1.bytes }
    }

    func freedBytes(in category: JunkCategory) -> Int64 {
        lastClean?.items.filter { $0.finding.category == category }.reduce(0) { $0 + $1.freedBytes } ?? 0
    }

    var totalBytes: Int64 { bytes(in: nil) }
    var volumeName: String {
        (try? volume?.url.resourceValues(forKeys: [.volumeNameKey]).volumeName) ?? "This Mac"
    }
    var largestCategory: JunkCategory? {
        JunkCategory.allCases.max { bytes(in: $0) < bytes(in: $1) }.flatMap { bytes(in: $0) > 0 ? $0 : nil }
    }

    var selectedFindings: [Finding] { findings.filter { selected.contains($0.id) } }
    var selectedBytes: Int64 { selectedFindings.reduce(0) { $0 + $1.bytes } }
    var selectionIsAllSafe: Bool { selectedFindings.allSatisfy(\.selectedByDefault) }

    var uncheckedSafeBytes: Int64 {
        findings.filter { $0.selectedByDefault && !selected.contains($0.id) }.reduce(0) { $0 + $1.bytes }
    }

    func selectedBytes(in category: JunkCategory) -> Int64 {
        findings(in: category).filter { selected.contains($0.id) }.reduce(0) { $0 + $1.bytes }
    }

    var paneSummaries: [JunkCategory: PaneSummary] {
        Dictionary(uniqueKeysWithValues: JunkCategory.allCases.map { ($0, paneSummary($0)) })
    }

    func paneSummary(_ category: JunkCategory) -> PaneSummary {
        PaneSummary(
            bytes: bytes(in: category),
            safeBytes: safeBytes(in: category),
            scanning: phase == .scanning && isCategoryScanning(category),
            cleanTargetBytes: cleanTargetBytesByCategory[category] ?? 0,
            cleanFreedBytes: cleanFreedBytesByCategory[category] ?? 0,
            cleanFinished: finishedCategories.contains(category),
            cleaningItem: cleanCurrent.flatMap { $0.category == category ? $0.name : nil },
            freedInLastClean: freedBytes(in: category)
        )
    }

    func openPane(_ category: JunkCategory) {
        dismissDone()
        selectedCategory = category
    }

    func isCategoryScanning(_ category: JunkCategory) -> Bool {
        RuleCatalog.rules(in: category).contains { activeRules.contains($0.id) }
    }

    func isSelected(_ id: Finding.ID) -> Bool { selected.contains(id) }

    func setSelected(_ id: Finding.ID, _ on: Bool) {
        if on { selected.insert(id) } else { selected.remove(id) }
    }

    func setSelected(_ ids: some Sequence<Finding.ID>, _ on: Bool) {
        if on { selected.formUnion(ids) } else { selected.subtract(ids) }
    }

    func apply(_ bulk: BulkSelection, in category: JunkCategory?) {
        let change = bulk.change(over: visibleFindings(in: category), selected: selected)
        selected.formUnion(change.tick)
        selected.subtract(change.untick)
    }

    func selectedCount(in category: JunkCategory) -> Int {
        findings(in: category).count { selected.contains($0.id) }
    }

    func exclude(_ excluded: [Finding]) {
        let ids = Set(excluded.map(\.id))
        excludedPaths.formUnion(excluded.map(\.url.path))
        findings.removeAll { ids.contains($0.id) }
        selected.subtract(ids)
    }

    func reveal(_ revealed: [Finding]) {
        NSWorkspace.shared.activateFileViewerSelecting(revealed.map(\.url))
    }

    var canClean: Bool { !selectedFindings.isEmpty && phase == .idle }

    var selectionNeedsConfirmation: Bool {
        cleanMode == .permanent || selectedFindings.contains { !$0.selectedByDefault }
    }

    func cleanNow() {
        guard canClean else { return }
        if selectionNeedsConfirmation { showCleanSheet = true } else { clean() }
    }

    var cleanFreedBytes: Int64 { cleanFreedBytesByCategory.values.reduce(0, +) }
    var cleanTargetCategories: [JunkCategory] {
        JunkCategory.allCases.filter { (cleanTargetBytesByCategory[$0] ?? 0) > 0 }
    }

    var selectedByRule: [SelectedGroup] {
        Dictionary(grouping: selectedFindings, by: \.ruleID)
            .compactMap { id, fs in RuleCatalog.rule(id).map { SelectedGroup(rule: $0, findings: fs.sorted { $0.bytes > $1.bytes }) } }
            .sorted { $0.risk != $1.risk ? $0.risk > $1.risk : $0.bytes > $1.bytes }
    }

    var selectedCommandCount: Int { selectedFindings.filter { if case .command = $0.action { true } else { false } }.count }

    func clean() {
        let paneBytes = Dictionary(grouping: selectedFindings, by: \.category).mapValues { $0.reduce(0) { $0 + $1.bytes } }
        let targets = selectedFindings.sorted {
            let a = paneBytes[$0.category] ?? 0, b = paneBytes[$1.category] ?? 0
            return a != b ? a < b : $0.bytes > $1.bytes
        }
        guard !targets.isEmpty, phase == .idle else { return }
        phase = .cleaning
        showCleanSheet = false
        selectedCategory = nil
        cleanTotal = targets.count
        cleanDone = 0
        cleanCurrent = nil
        cleanTargetBytes = targets.reduce(0) { $0 + $1.bytes }
        cleanTargetBytesByCategory = paneBytes
        cleanFreedBytesByCategory = [:]
        finishedCategories = []
        recentlyCleaned = []
        lastClean = nil
        trashEmptied = false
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
        case .starting(let f):
            if let previous = cleanCurrent, previous.category != f.category { finishedCategories.insert(previous.category) }
            cleanCurrent = f
        case .finished(let result):
            cleanDone += 1
            cleanFreedBytesByCategory[result.finding.category, default: 0] += result.freedBytes
            if result.freedBytes > 0 { recentlyCleaned = Array(([result] + recentlyCleaned).prefix(3)) }
            if cleanDone == cleanTotal { finishedCategories.insert(result.finding.category) }
        }
    }

    func dismissDone() { lastClean = nil }

    func show(notice text: String) {
        noticeTask?.cancel()
        notice = text
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    func restoreFromHistory(_ entries: [UndoEntry]) {
        let restored = restore(entries)
        guard !restored.isEmpty else { return }
        show(notice: "Put back \(counted(restored.count, "item")) · \(ByteFormat.string(restored.reduce(0) { $0 + $1.bytes })). Scan again to see them in the panes.")
    }

    private func restore(_ entries: [UndoEntry]) -> [UndoEntry] {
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
        if !restoredPaths.isEmpty {
            show(notice: "Put back \(counted(restoredPaths.count, "item")) from the Trash.")
        }
    }

    func showTrash() {
        let trash = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".Trash")
        NSWorkspace.shared.open(trash)
    }

    func emptyTrash() {
        do {
            try emptyTrashWithFinder()
        } catch {
            alert = AppAlert(title: "Could not empty the Trash", message: error.message)
        }
    }

    func emptyTrashWithFinder() throws(TrashError) {
        defer { refreshStatus() }
        let script = NSAppleScript(source: "tell application \"Finder\" to empty trash")
        var error: NSDictionary?
        script?.executeAndReturnError(&error)
        guard let error else {
            trashEmptied = true
            return
        }
        throw TrashError(
            code: error[NSAppleScript.errorNumber] as? Int,
            message: error[NSAppleScript.errorMessage] as? String ?? "Finder did not respond."
        )
    }
}

private extension RuleError {
    var looksLikePermissionDenied: Bool {
        let m = message.lowercased()
        return m.contains("permission") || m.contains("not permitted") || m.contains("eperm") || m.contains("eacces")
    }
}
