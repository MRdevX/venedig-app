import Foundation
import VenedigModel

public struct ToolchainVersionsRule: CleanupRule {
    public let id: RuleID = "toolchain-versions"
    public let name = "Old language versions"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "Node, Python and Rust versions installed by nvm, fnm, Volta, pyenv and rustup that are neither the default nor the newest. Listed for review, because a project may pin one in .nvmrc, .python-version or rust-toolchain."

    public init() {}

    struct Manager: Sendable {
        let title: String
        let language: String
        let versionsRel: String
        let defaultSelector: @Sendable (ScanContext) -> String?
    }

    static let managers = [
        Manager(title: "nvm", language: "Node", versionsRel: ".nvm/versions/node") { ctx in
            read(ctx, ".nvm/alias/default")
        },
        Manager(title: "fnm", language: "Node", versionsRel: "Library/Application Support/fnm/node-versions") { ctx in
            linkTarget(ctx, "Library/Application Support/fnm/aliases/default")
        },
        Manager(title: "fnm", language: "Node", versionsRel: ".local/share/fnm/node-versions") { ctx in
            linkTarget(ctx, ".local/share/fnm/aliases/default")
        },
        Manager(title: "Volta", language: "Node", versionsRel: ".volta/tools/image/node") { ctx in
            voltaDefault(ctx)
        },
        Manager(title: "pyenv", language: "Python", versionsRel: ".pyenv/versions") { ctx in
            read(ctx, ".pyenv/version")
        },
        Manager(title: "rustup", language: "Rust", versionsRel: ".rustup/toolchains") { ctx in
            rustupDefault(ctx)
        },
    ]

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for m in Self.managers {
            let installed = ctx.children(of: ctx.paths.home.appending(path: m.versionsRel, directoryHint: .isDirectory), directoriesOnly: true)
            let names = installed.map(\.lastPathComponent)
            guard names.count > 1, let newest = Versions.newest(names) else { continue }
            let selector = m.defaultSelector(ctx)
            let active = selector.flatMap { Self.resolve($0, in: names) }
            if selector != nil, active == nil { continue }
            let keep = Set([newest, active].compactMap { $0 })
            for dir in installed where !keep.contains(dir.lastPathComponent) {
                let detail = active.map { "\(m.title) default is \($0), newest is \(newest)" } ?? "Newest \(m.title) version is \(newest)"
                if let f = try await ctx.measure(dir, rule: self, name: "\(m.language) \(dir.lastPathComponent) (\(m.title))", detail: detail, selectedByDefault: false) { out.append(f) }
            }
        }
        return out
    }

    static func resolve(_ selector: String, in names: [String]) -> String? {
        let wanted = selector.trimmingCharacters(in: .whitespacesAndNewlines).trimmingPrefix("v")
        if let exact = names.first(where: { $0 == selector || $0.trimmingPrefix("v") == wanted }) { return exact }
        let matching = names.filter { $0.trimmingPrefix("v").hasPrefix(wanted + ".") || $0.hasPrefix(wanted + "-") }
        return wanted.isEmpty ? nil : Versions.newest(matching)
    }

    static func read(_ ctx: ScanContext, _ rel: String) -> String? {
        (try? String(contentsOf: ctx.paths.home.appending(path: rel), encoding: .utf8))?
            .split(whereSeparator: \.isNewline).first.map(String.init)
    }

    static func linkTarget(_ ctx: ScanContext, _ rel: String) -> String? {
        let path = ctx.paths.home.appending(path: rel).path
        guard let target = try? ctx.fileManager.destinationOfSymbolicLink(atPath: path) else { return nil }
        return target.split(separator: "/").last { $0.hasPrefix("v") }.map(String.init)
    }

    struct VoltaPlatform: Decodable { struct Node: Decodable { let runtime: String? }; let node: Node? }

    static func voltaDefault(_ ctx: ScanContext) -> String? {
        let url = ctx.paths.home.appending(path: ".volta/tools/user/platform.json")
        return (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(VoltaPlatform.self, from: $0) }?.node?.runtime
    }

    static func rustupDefault(_ ctx: ScanContext) -> String? {
        let url = ctx.paths.home.appending(path: ".rustup/settings.toml")
        guard let text = try? String(contentsOf: url, encoding: .utf8),
              let line = text.split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix("default_toolchain") }) else { return nil }
        return line.split(separator: "=", maxSplits: 1).last?.trimmingCharacters(in: CharacterSet(charactersIn: " \""))
    }
}
