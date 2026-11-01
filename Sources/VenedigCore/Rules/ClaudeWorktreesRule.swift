import Foundation
import VenedigModel

public struct ClaudeWorktreesRule: CleanupRule {
    public let id: RuleID = "claude-worktrees"
    public let name = "Claude Code worktrees"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "Git worktrees left behind by Claude Code sessions, each with its own node_modules and build output. A worktree is preselected when its branch is merged into the repo's default branch or it has had no commits for two weeks, and it has no uncommitted changes."
    public var staleAfterDays = 14
    public var maxDepth = 4

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for root in ctx.paths.projectRoots {
            for repo in findRepos(under: root, depth: maxDepth, ctx: ctx) {
                let wtRoot = repo.appending(path: ".claude/worktrees", directoryHint: .isDirectory)
                for wt in ctx.children(of: wtRoot, directoriesOnly: true) {
                    if let f = try await finding(worktree: wt, repo: repo, ctx: ctx) { out.append(f) }
                }
            }
        }
        return out
    }

    func findRepos(under root: URL, depth: Int, ctx: ScanContext) -> [URL] {
        var found: [URL] = []
        var frontier = [(root, 0)]
        let skip: Set<String> = ["node_modules", ".git", ".build", "build", "dist", "Pods", "DerivedData", ".next", "target", ".claude"]
        while let (dir, d) = frontier.popLast() {
            if ctx.exists(dir.appending(path: ".claude/worktrees")) { found.append(dir) }
            guard d < depth else { continue }
            for child in ctx.children(of: dir, directoriesOnly: true) where !skip.contains(child.lastPathComponent) && !child.lastPathComponent.hasPrefix(".") {
                frontier.append((child, d + 1))
            }
        }
        return found
    }

    func finding(worktree wt: URL, repo: URL, ctx: ScanContext) async throws -> Finding? {
        let size = try await ctx.walker.size(of: wt)
        guard size.bytes > 0 else { return nil }
        let git = GitInfo(shell: ctx.shell)
        let gitWorks = await git.isRepository(wt)
        let branch = gitWorks ? await git.branch(wt) : nil
        let dirty = gitWorks ? await git.isDirty(wt) : false
        let lastCommit = gitWorks ? await git.lastCommitDate(wt) : nil
        var mergedResult = false
        if let branch { mergedResult = await git.isMerged(branch: branch, in: repo) }
        let days = ctx.days(since: lastCommit ?? size.newestModification)

        var notes: [String] = []
        if !gitWorks { notes.append("no longer linked to the repo") }
        if let branch { notes.append(branch) }
        if mergedResult { notes.append("merged") }
        if dirty { notes.append("uncommitted changes") }
        if let days { notes.append(days == 0 ? "committed today" : "last commit \(days)d ago") }

        let stale = (days ?? 0) >= staleAfterDays
        let selected = !dirty && (mergedResult || stale || !gitWorks)
        return Finding(
            ruleID: id, category: category, url: wt, bytes: size.bytes, itemCount: size.fileCount,
            lastUsed: lastCommit ?? size.newestModification,
            name: "\(repo.lastPathComponent)/\(wt.lastPathComponent)",
            detail: notes.joined(separator: " · "),
            risk: dirty ? .destructive : .review,
            action: .removePath,
            selectedByDefault: selected
        )
    }

    public func didClean(_ findings: [Finding], _ ctx: CleanContext) async {
        guard !ctx.dryRun else { return }
        let repos = Set(findings.map { $0.url.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() })
        for repo in repos {
            _ = try? await ctx.shell.run(["git", "-C", repo.path, "worktree", "prune"])
        }
    }
}

struct GitInfo: Sendable {
    let shell: Shell

    func isRepository(_ dir: URL) async -> Bool {
        guard let r = try? await shell.run(["git", "-C", dir.path, "rev-parse", "--is-inside-work-tree"]), r.ok else { return false }
        return r.output.trimmingCharacters(in: .whitespacesAndNewlines) == "true"
    }

    func branch(_ dir: URL) async -> String? {
        guard let r = try? await shell.run(["git", "-C", dir.path, "rev-parse", "--abbrev-ref", "HEAD"]), r.ok else { return nil }
        let b = r.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return b.isEmpty || b == "HEAD" ? nil : b
    }

    func isDirty(_ dir: URL) async -> Bool {
        guard let r = try? await shell.run(["git", "-C", dir.path, "status", "--porcelain", "--untracked-files=normal"]), r.ok else { return false }
        return !r.output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func lastCommitDate(_ dir: URL) async -> Date? {
        guard let r = try? await shell.run(["git", "-C", dir.path, "log", "-1", "--format=%ct"]), r.ok,
              let t = TimeInterval(r.output.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        return Date(timeIntervalSince1970: t)
    }

    func defaultBranch(_ repo: URL) async -> String {
        if let r = try? await shell.run(["git", "-C", repo.path, "symbolic-ref", "--short", "refs/remotes/origin/HEAD"]), r.ok {
            let s = r.output.trimmingCharacters(in: .whitespacesAndNewlines)
            if let slash = s.firstIndex(of: "/") { return String(s[s.index(after: slash)...]) }
        }
        for c in ["main", "master", "develop"] {
            if let r = try? await shell.run(["git", "-C", repo.path, "rev-parse", "--verify", "--quiet", "refs/heads/\(c)"]), r.ok { return c }
        }
        return "HEAD"
    }

    func isMerged(branch: String, in repo: URL) async -> Bool {
        let base = await defaultBranch(repo)
        guard let r = try? await shell.run(["git", "-C", repo.path, "branch", "--merged", base, "--format=%(refname:short)"]), r.ok else { return false }
        return r.output.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.contains(branch)
    }
}
