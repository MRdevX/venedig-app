import Foundation
import Network

public typealias PhoneConnection = RemoteConnection<RemoteUpdate, RemoteCommand>

public struct DiscoveredMac: Sendable, Identifiable, Equatable {
    public var id: String { service.macID }
    public let service: RemoteService
    public let endpoint: NWEndpoint

    public func connect(with key: RemoteKey) -> PhoneConnection {
        PhoneConnection(to: endpoint, key: key)
    }
}

public final class RemoteBrowser: Sendable {
    public let results: AsyncStream<[DiscoveredMac]>
    private let browser: NWBrowser

    public init() {
        browser = NWBrowser(for: .bonjourWithTXTRecord(type: RemoteProtocol.serviceType, domain: nil), using: NWParameters())
        let (results, continuation) = AsyncStream<[DiscoveredMac]>.makeStream(bufferingPolicy: .bufferingNewest(1))
        self.results = results
        browser.browseResultsChangedHandler = { found, _ in
            let macs = found.compactMap { result -> DiscoveredMac? in
                guard case let .service(name, _, _, _) = result.endpoint,
                      case let .bonjour(txt) = result.metadata,
                      let service = RemoteService(name: name, txtRecord: txt)
                else { return nil }
                return DiscoveredMac(service: service, endpoint: result.endpoint)
            }
            continuation.yield(macs.sorted { $0.service.name < $1.service.name })
        }
        browser.stateUpdateHandler = { state in
            if case .cancelled = state { continuation.finish() }
        }
        continuation.onTermination = { [browser] _ in browser.cancel() }
        browser.start(queue: DispatchQueue(label: "com.targela.Venedig.remote.browser"))
    }

    public func stop() {
        browser.cancel()
    }
}
