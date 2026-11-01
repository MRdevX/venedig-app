import Foundation
import VenedigModel

public actor Scanner {
    public let rules: [any CleanupRule]
    public let context: ScanContext

    public init(rules: [any CleanupRule] = RuleCatalog.all, context: ScanContext = ScanContext()) {
        self.rules = rules
        self.context = context
    }

    public nonisolated func events(ruleIDs: Set<RuleID>? = nil, maxConcurrency: Int = 6) -> AsyncStream<ScanEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: ScanEvent.self, bufferingPolicy: .unbounded)
        let task = Task {
            let report = await self.run(ruleIDs: ruleIDs, maxConcurrency: maxConcurrency) { continuation.yield($0) }
            continuation.yield(.finished(report))
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    public func scan(ruleIDs: Set<RuleID>? = nil, maxConcurrency: Int = 6) async -> ScanReport {
        await run(ruleIDs: ruleIDs, maxConcurrency: maxConcurrency) { _ in }
    }

    private func run(ruleIDs: Set<RuleID>?, maxConcurrency: Int, emit: @Sendable @escaping (ScanEvent) -> Void) async -> ScanReport {
        let started = Date()
        let selected = rules.filter { ruleIDs?.contains($0.id) ?? true }
        let ctx = context

        let results = await withTaskGroup(of: (RuleID, Result<[Finding], any Error>).self, returning: [(RuleID, Result<[Finding], any Error>)].self) { group in
            var pending = selected[...]
            var running = 0
            var collected: [(RuleID, Result<[Finding], any Error>)] = []

            func launch(_ rule: any CleanupRule) {
                emit(.ruleStarted(rule.id))
                group.addTask {
                    do {
                        let findings = try await rule.scan(ctx)
                        for f in findings { emit(.finding(f)) }
                        emit(.ruleFinished(rule.id, findingCount: findings.count, bytes: findings.reduce(0) { $0 + $1.bytes }))
                        return (rule.id, .success(findings))
                    } catch {
                        let err = RuleError(ruleID: rule.id, message: String(describing: error))
                        emit(.ruleFailed(err))
                        return (rule.id, .failure(err))
                    }
                }
            }

            while running < maxConcurrency, let next = pending.popFirst() { launch(next); running += 1 }
            while let result = await group.next() {
                collected.append(result)
                if let next = pending.popFirst() { launch(next) }
            }
            return collected
        }

        var findings: [Finding] = []
        var errors: [RuleError] = []
        for (id, result) in results {
            switch result {
            case .success(let f): findings += f
            case .failure(let e): errors.append(e as? RuleError ?? RuleError(ruleID: id, message: String(describing: e)))
            }
        }
        findings.sort { $0.bytes > $1.bytes }
        return ScanReport(findings: findings, errors: errors, started: started, finished: Date())
    }
}
