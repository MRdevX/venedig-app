import Foundation
import VenedigModel

public struct MailDownloadsRule: CleanupRule {
    public let id: RuleID = "mail-downloads"
    public let name = "Mail attachments opened"
    public let category = JunkCategory.downloads
    public let risk = Risk.safe
    public let explanation = "Copies of attachments Mail saved when you opened them. The originals stay in the messages, and Mail saves a new copy the next time you open one. Only cleaned while Mail is not running."
    public let requiresFullDiskAccess = true

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let url = ctx.paths.library.appending(path: "Containers/com.apple.mail/Data/Library/Mail Downloads", directoryHint: .isDirectory)
        return try await ctx.measure(url, rule: self, name: "Mail Downloads", detail: "Opened attachments; the originals stay in Mail", selectedByDefault: true).map { [$0] } ?? []
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        ctx.processes.isRunning("Mail") ? "Quit Mail first" : nil
    }
}
