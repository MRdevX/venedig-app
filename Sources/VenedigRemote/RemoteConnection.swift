import Foundation
import Network

public enum RemoteConnectionError: Error, Equatable {
    case undecodable
    case frameTooLarge(Int)
    case handshakeTimedOut
}

public final class RemoteConnection<Incoming: Decodable & Sendable, Outgoing: Encodable & Sendable>: Sendable {
    public let messages: AsyncThrowingStream<Incoming, any Error>
    private let connection: NWConnection
    private let continuation: AsyncThrowingStream<Incoming, any Error>.Continuation

    private static var headerLength: Int { 4 }
    private static var maxFrameLength: Int { 64 << 20 }
    private static var handshakeTimeout: DispatchTimeInterval { .seconds(8) }

    public convenience init(to endpoint: NWEndpoint, key: RemoteKey) {
        self.init(NWConnection(to: endpoint, using: .venedig(keys: [key])))
    }

    init(_ connection: NWConnection) {
        self.connection = connection
        (messages, continuation) = AsyncThrowingStream.makeStream()
        connection.stateUpdateHandler = { [continuation, connection] state in
            switch state {
            case .failed(let error), .waiting(let error):
                continuation.finish(throwing: error)
                connection.cancel()
            case .cancelled:
                continuation.finish()
            default:
                break
            }
        }
        continuation.onTermination = { [connection] _ in connection.cancel() }
        receiveHeader()
        let queue = DispatchQueue(label: "com.targela.Venedig.remote.connection")
        connection.start(queue: queue)
        // A Bonjour endpoint resolves to several addresses; when one fails its TLS handshake the others can stall
        // without the connection ever reaching .failed, so a wrong key would otherwise hang forever.
        queue.asyncAfter(deadline: .now() + Self.handshakeTimeout) { [continuation, connection] in
            guard connection.state != .ready else { return }
            continuation.finish(throwing: RemoteConnectionError.handshakeTimedOut)
            connection.cancel()
        }
    }

    public func send(_ message: Outgoing) {
        let body: Data
        do {
            body = try JSONEncoder().encode(message)
        } catch {
            continuation.finish(throwing: error)
            return
        }
        var length = UInt32(body.count).bigEndian
        let frame = Data(bytes: &length, count: Self.headerLength) + body
        connection.send(content: frame, completion: .contentProcessed { [continuation] error in
            if let error { continuation.finish(throwing: error) }
        })
    }

    public func close() {
        connection.cancel()
    }

    private func receiveHeader() {
        connection.receive(minimumIncompleteLength: Self.headerLength, maximumLength: Self.headerLength) { [weak self] header, _, isComplete, error in
            guard let self else { return }
            guard let header, header.count == Self.headerLength else {
                finish(error, isComplete: isComplete)
                return
            }
            let length = Int(header.reduce(UInt32(0)) { $0 << 8 | UInt32($1) })
            guard length <= Self.maxFrameLength else {
                continuation.finish(throwing: RemoteConnectionError.frameTooLarge(length))
                return
            }
            receiveBody(length: length)
        }
    }

    private func receiveBody(length: Int) {
        connection.receive(minimumIncompleteLength: length, maximumLength: length) { [weak self] body, _, isComplete, error in
            guard let self else { return }
            guard let body, body.count == length else {
                finish(error, isComplete: isComplete)
                return
            }
            guard let message = try? JSONDecoder().decode(Incoming.self, from: body) else {
                continuation.finish(throwing: RemoteConnectionError.undecodable)
                return
            }
            continuation.yield(message)
            receiveHeader()
        }
    }

    private func finish(_ error: NWError?, isComplete: Bool) {
        if let error {
            continuation.finish(throwing: error)
        } else if isComplete {
            continuation.finish()
        }
    }
}
