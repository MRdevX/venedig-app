import Foundation
import Network
import Observation
import UIKit
import VenedigModel
import VenedigRemote

@MainActor
@Observable
final class RemoteModel {
    enum Link: Equatable {
        case choosing
        case needsCode(DiscoveredMac, problem: String?)
        case connecting(DiscoveredMac)
        case connected(DiscoveredMac)
        case lost(DiscoveredMac)
    }

    enum Screen { case overview, choose(JunkCategory), cleaning, done(RemoteCleanSummary) }

    private(set) var macs: [DiscoveredMac] = []
    private(set) var link: Link = .choosing
    private(set) var macName = ""
    private(set) var status = RemoteStatus()
    private(set) var findings: [Finding] = []
    private(set) var selection: Set<UUID> = []
    var refusal: String?
    var selectedCategory: JunkCategory? {
        didSet { searchText = "" }
    }
    var searchText = ""

    private static let reconnectDelay: Duration = .seconds(3)
    private static let lastMacKey = "lastMacID"

    private let browser = RemoteBrowser()
    private let keys = KeyStore()
    private var connection: PhoneConnection?

    func start() {
        Task {
            for await found in browser.results {
                macs = found
                reconnectIfWaiting()
            }
        }
    }

    func choose(_ mac: DiscoveredMac) {
        guard let secret = try? keys.secret(for: mac.id) else {
            link = .needsCode(mac, problem: nil)
            return
        }
        guard mac.service.knows(secret) else {
            try? keys.removeSecret(for: mac.id)
            link = .needsCode(mac, problem: "This Mac no longer knows this device. Pair it again.")
            return
        }
        connect(mac, key: .host(secret: secret), pairing: false)
    }

    func pair(_ mac: DiscoveredMac, code: String) {
        connect(mac, key: .pairing(code: code), pairing: true)
    }

    func disconnect() {
        UserDefaults.standard.removeObject(forKey: Self.lastMacKey)
        connection?.close()
        connection = nil
        link = .choosing
        macName = ""
        selectedCategory = nil
    }

    private func connect(_ mac: DiscoveredMac, key: RemoteKey, pairing: Bool) {
        connection?.close()
        link = .connecting(mac)
        let connection = mac.connect(with: key)
        self.connection = connection
        connection.send(.hello(version: RemoteProtocol.version, deviceName: UIDevice.current.name, pairing: pairing))
        Task {
            do {
                for try await update in connection.messages { apply(update, from: mac) }
                ended(connection, mac: mac, pairing: pairing, error: nil)
            } catch {
                ended(connection, mac: mac, pairing: pairing, error: error)
            }
        }
    }

    private func apply(_ update: RemoteUpdate, from mac: DiscoveredMac) {
        switch update {
        case .welcome(let snapshot):
            link = .connected(mac)
            macName = snapshot.macName
            status = snapshot.status
            findings = snapshot.findings.sorted { $0.bytes > $1.bytes }
            selection = snapshot.selection
            UserDefaults.standard.set(mac.id, forKey: Self.lastMacKey)
        case .paired(let hostKey):
            do {
                try keys.setSecret(hostKey, for: mac.id)
            } catch {
                refusal = "Paired, but this device could not save the key: \(error). You will need the code again next time."
            }
        case .status(let status):
            self.status = status
        case .findingsReset:
            findings = []
        case .findingsAdded(let added):
            let known = Set(findings.map(\.id))
            findings = (findings + added.filter { !known.contains($0.id) }).sorted { $0.bytes > $1.bytes }
        case .selection(let selection):
            self.selection = selection
        case .refused(let reason):
            refusal = reason
        }
    }

    private func ended(_ ended: PhoneConnection, mac: DiscoveredMac, pairing: Bool, error: (any Error)?) {
        guard connection === ended else { return }
        connection = nil
        let wasConnected = if case .connected = link { true } else { false }
        guard pairing, !wasConnected else {
            link = .lost(mac)
            Task {
                try? await Task.sleep(for: Self.reconnectDelay)
                reconnectIfWaiting()
            }
            return
        }
        link = .needsCode(mac, problem: Self.codeWasRejected(error)
            ? "That code did not work. Check the code on the Mac and try again."
            : "Could not reach the Mac. Make sure Venedig is open there.")
    }

    private static func codeWasRejected(_ error: (any Error)?) -> Bool {
        if error as? RemoteConnectionError == .handshakeTimedOut { return true }
        if case .tls = error as? NWError { return true }
        return false
    }

    private func reconnectIfWaiting() {
        switch link {
        case .lost(let mac):
            choose(macs.first { $0.id == mac.id } ?? mac)
        case .choosing:
            if let last = UserDefaults.standard.string(forKey: Self.lastMacKey), let mac = macs.first(where: { $0.id == last }) {
                choose(mac)
            }
        default:
            break
        }
    }

    private func send(_ command: RemoteCommand) {
        connection?.send(command)
    }

    func scan() { send(.scan) }
    func cancelScan() { send(.cancelScan) }
    func cancelClean() { send(.cancelClean) }
    func emptyTrash() { send(.emptyTrash) }
    func dismissDone() { send(.dismissDone) }
    func clean() { send(.clean(status.cleanMode)) }

    func setSelected(_ id: Finding.ID, _ on: Bool) {
        send(.setSelected(ids: [id], on: on))
    }

    func selectAllSafe(in category: JunkCategory) {
        send(.setSelected(ids: visibleFindings(in: category).filter { $0.risk != .destructive }.map(\.id), on: true))
    }

    func deselectAll(in category: JunkCategory) {
        send(.setSelected(ids: visibleFindings(in: category).map(\.id), on: false))
    }

    func openPane(_ category: JunkCategory) {
        if status.lastClean != nil { dismissDone() }
        selectedCategory = category
    }

    var screen: Screen {
        if let lastClean = status.lastClean { return .done(lastClean) }
        if status.phase == .cleaning { return .cleaning }
        if let selectedCategory { return .choose(selectedCategory) }
        return .overview
    }

    var hasScanned: Bool { status.lastScan != nil }
    var canClean: Bool { !selection.isEmpty && status.phase == .idle }

    func pane(_ category: JunkCategory) -> PaneSummary { status.panes[category] ?? PaneSummary() }
    var totalBytes: Int64 { status.panes.values.reduce(0) { $0 + $1.bytes } }
    var safeBytes: Int64 { status.panes.values.reduce(0) { $0 + $1.safeBytes } }
    var reviewBytes: Int64 { status.panes.values.reduce(0) { $0 + $1.reviewBytes } }
    var cleanFreedBytes: Int64 { status.panes.values.reduce(0) { $0 + $1.cleanFreedBytes } }

    var largestCategory: JunkCategory? {
        JunkCategory.allCases.max { pane($0).bytes < pane($1).bytes }.flatMap { pane($0).bytes > 0 ? $0 : nil }
    }

    var cleanTargetPanes: Int { status.panes.values.filter { $0.cleanTargetBytes > 0 }.count }
    var cleanFinishedPanes: Int { status.panes.values.filter(\.cleanFinished).count }

    func findings(in category: JunkCategory) -> [Finding] {
        findings.filter { $0.category == category }
    }

    func visibleFindings(in category: JunkCategory) -> [Finding] {
        findings(in: category).filter { f in
            searchText.isEmpty || f.name.localizedCaseInsensitiveContains(searchText) || f.detail.localizedCaseInsensitiveContains(searchText) || f.url.path.localizedCaseInsensitiveContains(searchText)
        }
    }

    var selectedFindings: [Finding] { findings.filter { selection.contains($0.id) } }
    var selectedBytes: Int64 { selectedFindings.reduce(0) { $0 + $1.bytes } }

    func selectedBytes(in category: JunkCategory) -> Int64 {
        findings(in: category).filter { selection.contains($0.id) }.reduce(0) { $0 + $1.bytes }
    }
}
