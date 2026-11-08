import Foundation
import Observation
import VenedigCore
import VenedigModel
import VenedigRemote

@MainActor
@Observable
final class RemoteHost {
    struct Device: Identifiable {
        let id: UUID
        let name: String
    }

    var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "remoteEnabled")
            if !enabled { pairingCode = nil; closeSessions() }
            restartListener()
        }
    }
    private(set) var pairingCode: String?
    private(set) var listening = false
    private(set) var devices: [Device] = []
    private(set) var problem: String?

    private static let maxFailedPairings = 3
    private static let pushInterval: Duration = .milliseconds(250)
    private static let hostKeyAccount = "host"

    private let model: AppModel
    private let keys = KeyStore()
    private let macID: String
    private let macName = Host.current().localizedName ?? "Mac"
    private var listener: RemoteListener?
    private var sessions: [UUID: Session] = [:]
    private var failedPairings = 0
    private var pushScheduled = false

    private final class Session {
        let connection: HostConnection
        let name: String
        var status: RemoteStatus?
        var findingIDs: Set<UUID> = []
        var selection: Set<UUID> = []

        init(connection: HostConnection, name: String) {
            self.connection = connection
            self.name = name
        }
    }

    init(model: AppModel) {
        self.model = model
        let defaults = UserDefaults.standard
        if let id = defaults.string(forKey: "remoteMacID") {
            macID = id
        } else {
            macID = UUID().uuidString
            defaults.set(macID, forKey: "remoteMacID")
        }
        enabled = defaults.bool(forKey: "remoteEnabled")
        restartListener()
        observeModel()
    }

    func openPairing() {
        failedPairings = 0
        pairingCode = RemoteKey.randomPairingCode()
        restartListener()
    }

    func closePairing() {
        pairingCode = nil
        restartListener()
    }

    func forgetDevices() {
        do {
            try keys.removeSecret(for: Self.hostKeyAccount)
        } catch {
            problem = "Could not reset the pairing key: \(error)"
        }
        closeSessions()
        restartListener()
    }

    private func hostSecret() throws -> Data {
        if let secret = try keys.secret(for: Self.hostKeyAccount) { return secret }
        let secret = RemoteKey.randomSecret()
        try keys.setSecret(secret, for: Self.hostKeyAccount)
        return secret
    }

    private func restartListener() {
        listener?.stop()
        listener = nil
        listening = false
        guard enabled else { return }
        do {
            let secret = try hostSecret()
            var acceptedKeys = [RemoteKey.host(secret: secret)]
            if let pairingCode { acceptedKeys.append(.pairing(code: pairingCode)) }
            let service = RemoteService(name: macName, macID: macID, hostKeyFingerprint: RemoteKey.fingerprint(of: secret), pairingOpen: pairingCode != nil)
            let listener = try RemoteListener(keys: acceptedKeys, advertising: service)
            self.listener = listener
            Task {
                do {
                    _ = try await listener.start()
                    guard self.listener === listener else { return }
                    listening = true
                    problem = nil
                } catch {
                    guard self.listener === listener else { return }
                    problem = "iPhone and iPad cannot reach this Mac: \(error.localizedDescription)"
                }
            }
            Task {
                for await connection in listener.connections { serve(connection) }
            }
        } catch {
            problem = "iPhone and iPad cannot reach this Mac: \(error)"
        }
    }

    private func serve(_ connection: HostConnection) {
        Task {
            let id = UUID()
            do {
                for try await command in connection.messages {
                    if let session = sessions[id] {
                        handle(command, from: session)
                    } else if !greet(command, connection: connection, id: id) {
                        break
                    }
                }
            } catch {
                if sessions[id] == nil { noteFailedHandshake() }
            }
            connection.close()
            sessions[id] = nil
            devices.removeAll { $0.id == id }
        }
    }

    private func greet(_ command: RemoteCommand, connection: HostConnection, id: UUID) -> Bool {
        guard case let .hello(version, deviceName, pairing) = command else { return false }
        guard version == RemoteProtocol.version else {
            connection.send(.refused(version < RemoteProtocol.version ? "Update Venedig on this iPhone or iPad." : "Update Venedig on the Mac."))
            return false
        }
        if pairing, pairingCode != nil {
            do {
                connection.send(.paired(hostKey: try hostSecret()))
            } catch {
                connection.send(.refused("The Mac could not read its pairing key."))
                return false
            }
            closePairing()
        }
        let session = Session(connection: connection, name: deviceName)
        sessions[id] = session
        devices.append(Device(id: id, name: deviceName))
        session.status = status
        session.findingIDs = Set(model.findings.map(\.id))
        session.selection = model.selected
        connection.send(.welcome(RemoteSnapshot(macName: macName, status: status, findings: model.findings, selection: model.selected)))
        return true
    }

    private func noteFailedHandshake() {
        guard pairingCode != nil else { return }
        failedPairings += 1
        if failedPairings >= Self.maxFailedPairings { openPairing() }
    }

    private func handle(_ command: RemoteCommand, from session: Session) {
        switch command {
        case .hello:
            break
        case .scan:
            model.dismissDone()
            model.scan()
        case .cancelScan:
            model.cancelScan()
        case let .setSelected(ids, on):
            let known = Dictionary(uniqueKeysWithValues: model.findings.map { ($0.id, $0) })
            for id in ids {
                guard let finding = known[id] else { continue }
                if on, ids.count > 1, finding.risk == .destructive { continue }
                model.setSelected(id, on)
            }
        case let .clean(mode):
            guard mode == model.cleanMode else {
                session.connection.send(.refused(mode == .trash ? "The Mac is now set to delete permanently. Check the cleanup again." : "The Mac is now set to move to Trash. Check the cleanup again."))
                return
            }
            guard model.canClean else {
                session.connection.send(.refused("The Mac is busy or nothing is selected."))
                return
            }
            model.clean()
        case .cancelClean:
            model.cancelClean()
        case .emptyTrash:
            do {
                try model.emptyTrashWithFinder()
            } catch {
                session.connection.send(.refused(error.code == TrashError.automationDenied
                    ? "Allow Venedig to control Finder on the Mac: System Settings › Privacy & Security › Automation."
                    : error.message))
            }
        case .dismissDone:
            model.dismissDone()
        }
    }

    private func closeSessions() {
        for session in sessions.values { session.connection.close() }
        sessions = [:]
        devices = []
    }

    private func observeModel() {
        withObservationTracking {
            _ = status
            _ = model.findings
            _ = model.selected
        } onChange: { [weak self] in
            Task { @MainActor in self?.schedulePush() }
        }
    }

    private func schedulePush() {
        observeModel()
        guard !pushScheduled else { return }
        pushScheduled = true
        Task {
            try? await Task.sleep(for: Self.pushInterval)
            pushScheduled = false
            push()
        }
    }

    private func push() {
        guard !sessions.isEmpty else { return }
        let status = status
        let findings = model.findings
        let ids = Set(findings.map(\.id))
        let selection = model.selected
        for session in sessions.values {
            if ids != session.findingIDs {
                if ids.isSuperset(of: session.findingIDs) {
                    session.connection.send(.findingsAdded(findings.filter { !session.findingIDs.contains($0.id) }))
                } else {
                    session.connection.send(.findingsReset)
                    session.connection.send(.findingsAdded(findings))
                }
                session.findingIDs = ids
            }
            if selection != session.selection {
                session.connection.send(.selection(selection))
                session.selection = selection
            }
            if status != session.status {
                session.connection.send(.status(status))
                session.status = status
            }
        }
    }

    private var status: RemoteStatus {
        RemoteStatus(
            phase: phase,
            rulesDone: model.rulesDone,
            ruleTotal: model.ruleTotal,
            failedChecks: model.errors.count,
            lastScan: model.lastScan,
            diskTotalBytes: model.volume?.totalBytes,
            diskAvailableBytes: model.volume?.availableBytes,
            fullDiskAccessMissing: model.fdaStatus == .denied,
            cleanMode: model.cleanMode,
            panes: model.paneSummaries,
            cleanDone: model.cleanDone,
            cleanTotal: model.cleanTotal,
            cleanTargetBytes: model.cleanTargetBytes,
            cleanCurrentItem: model.cleanCurrent?.name,
            recentlyCleaned: model.recentlyCleaned.map { .init(name: $0.finding.name, bytes: $0.finding.bytes) },
            lastClean: model.lastClean.map(Self.summary)
        )
    }

    private var phase: RemoteStatus.Phase {
        switch model.phase {
        case .idle: .idle
        case .scanning: .scanning
        case .cleaning: .cleaning
        }
    }

    private static func summary(_ report: CleanReport) -> RemoteCleanSummary {
        func problem(_ item: CleanItemResult) -> RemoteCleanSummary.Problem {
            let reason = switch item.outcome {
            case .skipped(let reason), .failed(let reason): reason
            default: ""
            }
            return RemoteCleanSummary.Problem(name: item.finding.name, bytes: item.finding.bytes, reason: reason)
        }
        return RemoteCleanSummary(
            itemCount: report.attempted.count,
            freedBytes: report.freedBytes,
            trashedBytes: report.trashedBytes,
            freeBefore: report.freeBefore,
            freeAfter: report.freeAfter,
            skipped: report.skipped.map(problem),
            failed: report.failed.map(problem)
        )
    }
}
