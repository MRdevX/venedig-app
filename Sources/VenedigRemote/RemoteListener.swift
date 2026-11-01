import Foundation
import Network

public typealias HostConnection = RemoteConnection<RemoteCommand, RemoteUpdate>

public final class RemoteListener: Sendable {
    public let connections: AsyncStream<HostConnection>
    private let listener: NWListener
    private let continuation: AsyncStream<HostConnection>.Continuation

    public init(keys: [RemoteKey], advertising service: RemoteService?) throws {
        listener = try NWListener(using: .venedig(keys: keys))
        if let service {
            listener.service = NWListener.Service(name: service.name, type: RemoteProtocol.serviceType, txtRecord: service.txtRecord)
        }
        (connections, continuation) = AsyncStream.makeStream()
        listener.newConnectionHandler = { [continuation] connection in
            continuation.yield(HostConnection(connection))
        }
    }

    public func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { (ready: CheckedContinuation<UInt16, any Error>) in
            let resumed = Resumed()
            listener.stateUpdateHandler = { [listener, continuation] state in
                switch state {
                case .ready:
                    if resumed.claim() { ready.resume(returning: listener.port?.rawValue ?? 0) }
                case .failed(let error):
                    if resumed.claim() { ready.resume(throwing: error) }
                    continuation.finish()
                case .cancelled:
                    continuation.finish()
                default:
                    break
                }
            }
            listener.start(queue: DispatchQueue(label: "com.targela.Venedig.remote.listener"))
        }
    }

    public func stop() {
        listener.cancel()
    }
}

public struct RemoteService: Sendable, Equatable {
    public let name: String
    public let macID: String
    public let hostKeyFingerprint: String
    public let pairingOpen: Bool

    public init(name: String, macID: String, hostKeyFingerprint: String, pairingOpen: Bool) {
        self.name = name
        self.macID = macID
        self.hostKeyFingerprint = hostKeyFingerprint
        self.pairingOpen = pairingOpen
    }

    public func knows(_ secret: Data) -> Bool {
        RemoteKey.fingerprint(of: secret) == hostKeyFingerprint
    }

    var txtRecord: NWTXTRecord {
        NWTXTRecord(["id": macID, "key": hostKeyFingerprint, "pairing": pairingOpen ? "1" : "0", "v": String(RemoteProtocol.version)])
    }

    init?(name: String, txtRecord: NWTXTRecord) {
        guard let id = txtRecord["id"], let key = txtRecord["key"] else { return nil }
        self.init(name: name, macID: id, hostKeyFingerprint: key, pairingOpen: txtRecord["pairing"] == "1")
    }
}

private final class Resumed: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func claim() -> Bool {
        lock.withLock {
            defer { done = true }
            return !done
        }
    }
}
