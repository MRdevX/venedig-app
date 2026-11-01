import Foundation
import VenedigModel

public enum SimCtl {
    public struct DeviceList: Decodable, Sendable {
        public let devices: [String: [Device]]
    }

    public struct Device: Decodable, Sendable {
        public let udid: String
        public let name: String
        public let state: String
        public let isAvailable: Bool
        public let dataPath: String
        public let dataPathSize: Int64?
        public let logPath: String?
        public let logPathSize: Int64?
        public let lastUsedAt: String?
        public let deviceTypeIdentifier: String?
        public let availabilityError: String?
    }

    public struct Runtime: Decodable, Sendable {
        public let identifier: String
        public let runtimeIdentifier: String
        public let version: String
        public let build: String
        public let platformIdentifier: String
        public let state: String
        public let sizeBytes: Int64?
        public let lastUsedAt: String?
        public let deletable: Bool?
        public let mountPath: String?
    }

    public static func platformName(_ runtimeID: String) -> String {
        let tail = runtimeID.split(separator: ".").last.map(String.init) ?? runtimeID
        let parts = tail.split(separator: "-")
        guard parts.count >= 2 else { return tail }
        return "\(parts[0]) \(parts.dropFirst().joined(separator: "."))"
    }

    nonisolated(unsafe) static let isoDate: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    public static func date(_ s: String?) -> Date? { s.flatMap { isoDate.date(from: $0) } }
}

public struct SimulatorDevicesRule: CleanupRule {
    public let id: RuleID = "simulator-devices"
    public let name = "Simulator devices"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "Each simulator device keeps its own data folder (apps, caches, photos). Devices whose runtime is gone are unusable and preselected. Others are listed by size and last use; deleting one is like wiping a phone, Xcode can recreate the device type any time."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let list: SimCtl.DeviceList
        do {
            list = try await ctx.shell.json(SimCtl.DeviceList.self, ["xcrun", "simctl", "list", "devices", "-j"])
        } catch {
            return []
        }
        return try await findings(from: list, ctx: ctx)
    }

    func findings(from list: SimCtl.DeviceList, ctx: ScanContext) async throws -> [Finding] {
        var out: [Finding] = []
        for (runtimeID, devices) in list.devices {
            let platform = SimCtl.platformName(runtimeID)
            for d in devices {
                let dataURL = URL(fileURLWithPath: d.dataPath)
                let deviceDir = dataURL.deletingLastPathComponent()
                var bytes = d.dataPathSize ?? 0
                if bytes == 0, ctx.exists(dataURL) { bytes = try await ctx.walker.size(of: dataURL).bytes }
                bytes += d.logPathSize ?? 0
                guard bytes > 0 || !d.isAvailable else { continue }
                let last = SimCtl.date(d.lastUsedAt)
                let days = ctx.days(since: last)
                let detail: String
                if !d.isAvailable {
                    detail = "Unavailable: \(d.availabilityError ?? "runtime missing")"
                } else if d.state == "Booted" {
                    detail = "\(platform), booted now"
                } else if let days {
                    detail = "\(platform), used \(days == 0 ? "today" : "\(days) days ago")"
                } else {
                    detail = "\(platform), never booted"
                }
                out.append(Finding(
                    ruleID: id, category: category, url: deviceDir, bytes: bytes, itemCount: 1,
                    lastUsed: last, name: d.name, detail: detail,
                    risk: d.isAvailable ? .review : .safe,
                    action: .command(["xcrun", "simctl", "delete", d.udid]),
                    selectedByDefault: !d.isAvailable
                ))
            }
        }
        return out
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        guard case .command(let argv) = finding.action, let udid = argv.last else { return nil }
        if let r = try? await ctx.shell.run(["xcrun", "simctl", "list", "devices", "booted", "-j"]), r.output.contains(udid) {
            return "Device is booted; shut it down first"
        }
        return nil
    }
}

public struct SimulatorRuntimesRule: CleanupRule {
    public let id: RuleID = "simulator-runtimes"
    public let name = "Simulator runtimes"
    public let category = JunkCategory.developer
    public let risk = Risk.review
    public let explanation = "Downloaded simulator OS images (7-8 GB each). A runtime that no simulator device uses is preselected. Xcode re-downloads a runtime from Settings > Components when you need it."

    public init() {}

    public func scan(_ ctx: ScanContext) async throws -> [Finding] {
        let runtimes: [String: SimCtl.Runtime]
        let devices: SimCtl.DeviceList
        do {
            runtimes = try await ctx.shell.json([String: SimCtl.Runtime].self, ["xcrun", "simctl", "runtime", "list", "-j"])
            devices = try await ctx.shell.json(SimCtl.DeviceList.self, ["xcrun", "simctl", "list", "devices", "-j"])
        } catch {
            return []
        }
        return findings(runtimes: Array(runtimes.values), devices: devices, ctx: ctx)
    }

    func findings(runtimes: [SimCtl.Runtime], devices: SimCtl.DeviceList, ctx: ScanContext) -> [Finding] {
        let referenced: Set<String> = Set(devices.devices.compactMap { key, list in list.isEmpty ? nil : key })
        return runtimes.compactMap { r in
            guard r.deletable ?? true, let bytes = r.sizeBytes, bytes > 0 else { return nil }
            let used = referenced.contains(r.runtimeIdentifier)
            let deviceCount = devices.devices[r.runtimeIdentifier]?.count ?? 0
            let last = SimCtl.date(r.lastUsedAt)
            let detail = used
                ? "\(deviceCount) device\(deviceCount == 1 ? " uses" : "s use") this runtime"
                : "No simulator device uses this runtime"
            return Finding(
                ruleID: id, category: category,
                url: URL(fileURLWithPath: r.mountPath ?? "/Library/Developer/CoreSimulator/Volumes"),
                bytes: bytes, itemCount: 1, lastUsed: last,
                name: "\(SimCtl.platformName(r.runtimeIdentifier)) (\(r.build))",
                detail: detail, risk: .review,
                action: .command(["xcrun", "simctl", "runtime", "delete", r.identifier]),
                selectedByDefault: !used
            )
        }
    }

    public func preflight(_ finding: Finding, _ ctx: CleanContext) async -> String? {
        if let r = try? await ctx.shell.run(["xcrun", "simctl", "list", "devices", "booted", "-j"]),
           let list = try? JSONDecoder().decode(SimCtl.DeviceList.self, from: r.stdout),
           list.devices.values.contains(where: { !$0.isEmpty }) {
            return "Shut down all simulators before deleting a runtime"
        }
        return nil
    }
}
