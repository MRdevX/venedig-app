import Foundation
import Testing
@testable import VenedigCore

@Suite struct ToolRuleTests {
    static let brewOutput = """
    ==> Would autoremove 1 unneeded formula:
    openssl@3
    Would remove (empty directory): /opt/homebrew/lib/gio/modules
    Would remove (empty directory): /opt/homebrew/lib/gio
    Would remove: /opt/homebrew/Library/Homebrew/vendor/portable-ruby/4.0.7 (1,707 files, 34.6MB)
    Would remove: /opt/homebrew/Library/Homebrew/vendor/portable-ruby/4.0.7_1 (1,707 files, 34.6MB)
    ==> This operation would free approximately 69.3MB of disk space.
    """

    @Test func brewSummaryBecomesOneCommandFinding() {
        let findings = HomebrewCleanupRule().findings(from: Self.brewOutput, brew: "/opt/homebrew/bin/brew", prefix: "/opt/homebrew")
        #expect(findings.count == 1)
        #expect(findings.first?.bytes == 69_300_000)
        #expect(findings.first?.itemCount == 4)
        #expect(findings.first?.action == .command(["/opt/homebrew/bin/brew", "cleanup", "--prune=all"]))
        #expect(findings.first?.selectedByDefault == true)
    }

    @Test func brewWithNothingToCleanYieldsNoFinding() {
        #expect(HomebrewCleanupRule().findings(from: "", brew: "/opt/homebrew/bin/brew", prefix: "/opt/homebrew").isEmpty)
    }
}
