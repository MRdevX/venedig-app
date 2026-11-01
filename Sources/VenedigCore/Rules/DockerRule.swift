import Foundation
import VenedigModel

public struct DockerRule: CleanupRule {
    public let id: RuleID = "docker-reclaimable"
    public let name = "Docker reclaimable space"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "What `docker system df` reports as reclaimable: the build cache is preselected, unused images are listed for review because pulling them again costs time, and unused volumes are never preselected because they can hold data."

    public init() {}

    struct Usage: Decodable {
        let kind: String
        let reclaimable: String
        enum CodingKeys: String, CodingKey { case kind = "Type", reclaimable = "Reclaimable" }
        var reclaimableBytes: Int64 { ByteParse.bytes(String(reclaimable.split(separator: " ").first ?? "")) ?? 0 }
    }

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        guard let docker = Tools.locate("docker", in: ctx) else { return [] }
        let result = try await ctx.shell.run([docker, "system", "df", "--format", "{{json .}}"], timeout: 60)
        guard result.ok else { return [] }
        let dataRoot = ctx.paths.library.appending(path: "Containers/com.docker.docker", directoryHint: .isDirectory)
        let url = ctx.exists(dataRoot) ? dataRoot : ctx.paths.home.appending(path: ".docker/contexts", directoryHint: .isDirectory)
        return findings(from: result.output, docker: docker, url: url)
    }

    func findings(from output: String, docker: String, url: URL) -> [Finding] {
        let usages = output.split(separator: "\n").compactMap { try? JSONDecoder().decode(Usage.self, from: Data($0.utf8)) }
        return usages.compactMap { u in
            guard u.reclaimableBytes > 0 else { return nil }
            let (name, detail, argv, risk, selected): (String, String, [String], Risk, Bool)
            switch u.kind {
            case "Images": (name, detail, argv, risk, selected) = ("Unused Docker images", "Images no container uses; pulled again on demand", ["image", "prune", "-a", "-f"], .review, false)
            case "Build Cache": (name, detail, argv, risk, selected) = ("Docker build cache", "Layer cache rebuilt by the next build", ["builder", "prune", "-a", "-f"], .safe, true)
            case "Local Volumes": (name, detail, argv, risk, selected) = ("Unused Docker volumes", "Volumes no container uses; may hold database data", ["volume", "prune", "-f"], .destructive, false)
            default: return nil
            }
            return Finding(
                ruleID: id, category: category, url: url, bytes: u.reclaimableBytes, itemCount: 1, lastUsed: nil,
                name: name, detail: detail, risk: risk, action: .command([docker] + argv), selectedByDefault: selected
            )
        }
    }
}
