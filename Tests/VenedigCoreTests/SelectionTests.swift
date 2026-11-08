import Foundation
import Testing
import VenedigModel

@Suite struct SelectionTests {
    private func finding(_ name: String, bytes: Int64 = 1, lastUsed: Date? = nil, risk: Risk = .safe, preselected: Bool = false) -> Finding {
        Finding(ruleID: "test", category: .developer, url: URL(fileURLWithPath: "/tmp/\(name)"), bytes: bytes, itemCount: 1, lastUsed: lastUsed, name: name, detail: "", risk: risk, selectedByDefault: preselected)
    }

    @Test func largestFirstBreaksTiesByName() {
        let rows = [finding("b", bytes: 5), finding("a", bytes: 5), finding("c", bytes: 9)]
        #expect(rows.sorted(using: FindingOrder.largestFirst).map(\.name) == ["c", "a", "b"])
    }

    @Test func reversingAKeyKeepsTheTieBreakLargestFirst() {
        let rows = [finding("x", bytes: 1, risk: .review), finding("y", bytes: 7, risk: .review), finding("z", bytes: 3, risk: .safe)]
        #expect(rows.sorted(using: FindingOrder(.risk, order: .reverse)).map(\.name) == ["y", "x", "z"])
    }

    @Test func unknownLastUsedSortsLastInBothDirections() {
        let old = Date(timeIntervalSince1970: 0), new = Date(timeIntervalSince1970: 1_000)
        let rows = [finding("never"), finding("new", lastUsed: new), finding("old", lastUsed: old)]
        #expect(rows.sorted(using: FindingOrder(.lastUsed)).map(\.name) == ["old", "new", "never"])
        #expect(rows.sorted(using: FindingOrder(.lastUsed, order: .reverse)).map(\.name) == ["new", "old", "never"])
    }

    @Test func namesSortNaturally() {
        let rows = [finding("item10"), finding("item2")]
        #expect(rows.sorted(using: FindingOrder(.name)).map(\.name) == ["item2", "item10"])
    }

    @Test func bulkTickNeverTicksDestructiveItems() {
        let safe = finding("safe"), risky = finding("risky", risk: .destructive)
        #expect(BulkSelection.all.change(over: [safe, risky], selected: []).tick == [safe.id])
        #expect(BulkSelection.invert.change(over: [safe, risky], selected: []).tick == [safe.id])
    }

    @Test func invertUnticksWhatWasTicked() {
        let a = finding("a"), b = finding("b"), risky = finding("risky", risk: .destructive)
        let change = BulkSelection.invert.change(over: [a, b, risky], selected: [a.id, risky.id])
        #expect(change.tick == [b.id])
        #expect(change.untick == [a.id, risky.id])
    }

    @Test func recommendedResetsToTheRuleDefaults() {
        let pre = finding("pre", preselected: true), extra = finding("extra")
        let change = BulkSelection.recommended.change(over: [pre, extra], selected: [extra.id])
        #expect(change.tick == [pre.id])
        #expect(change.untick == [extra.id])
    }

    @Test func untickAllLeavesNothingTicked() {
        let a = finding("a"), b = finding("b", risk: .destructive)
        #expect(BulkSelection.none.change(over: [a, b], selected: [a.id, b.id]).untick == [a.id, b.id])
    }
}
