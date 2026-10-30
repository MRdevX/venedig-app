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

extension ToolRuleTests {
    static let dockerOutput = """
    {"Active":"1","Reclaimable":"466.2MB (52%)","Size":"881.9MB","TotalCount":"5","Type":"Images"}
    {"Active":"1","Reclaimable":"0B (0%)","Size":"192.5kB","TotalCount":"1","Type":"Containers"}
    {"Active":"0","Reclaimable":"299.1MB (100%)","Size":"299.1MB","TotalCount":"1","Type":"Local Volumes"}
    {"Active":"0","Reclaimable":"1.2GB","Size":"1.2GB","TotalCount":"12","Type":"Build Cache"}
    """

    @Test func dockerUsageMapsToRiskPerType() {
        let findings = DockerRule().findings(from: Self.dockerOutput, docker: "/usr/local/bin/docker", url: URL(fileURLWithPath: "/tmp/docker"))
        #expect(findings.count == 3)
        let images = findings.first { $0.name == "Unused Docker images" }
        #expect(images?.bytes == 466_200_000 && images?.risk == .review && images?.selectedByDefault == false)
        let cache = findings.first { $0.name == "Docker build cache" }
        #expect(cache?.bytes == 1_200_000_000 && cache?.risk == .safe && cache?.selectedByDefault == true)
        #expect(cache?.action == .command(["/usr/local/bin/docker", "builder", "prune", "-a", "-f"]))
        let volumes = findings.first { $0.name == "Unused Docker volumes" }
        #expect(volumes?.risk == .destructive && volumes?.selectedByDefault == false)
    }
}
