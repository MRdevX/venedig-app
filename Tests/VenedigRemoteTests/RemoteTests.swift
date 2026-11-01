import Foundation
import Network
import Testing
import VenedigModel
@testable import VenedigRemote

@Suite struct RemoteMessageTests {
    @Test func commandsAndUpdatesSurviveTheWire() throws {
        let finding = Finding(ruleID: "xcode.derived-data", category: .developer, url: URL(fileURLWithPath: "/tmp/DerivedData/App-abc"), bytes: 42, itemCount: 3, lastUsed: Date(timeIntervalSince1970: 1_700_000_000), name: "App", detail: "Untouched for 40 days", risk: .safe, selectedByDefault: true)
        let commands: [RemoteCommand] = [.hello(version: 1, deviceName: "iPad", pairing: true), .setSelected(ids: [finding.id], on: true), .clean(.trash), .cancelClean]
        let summary = RemoteCleanSummary(itemCount: 2, freedBytes: 42, trashedBytes: 42, freeBefore: 1, freeAfter: 43, skipped: [.init(name: "Xcode", bytes: 7, reason: "Xcode is running")], failed: [])
        let status = RemoteStatus(phase: .cleaning, panes: [.developer: PaneSummary(bytes: 49, safeBytes: 42, cleaningItem: "App")], cleanCurrentItem: "App", lastClean: summary)
        let updates: [RemoteUpdate] = [.status(status), .findingsAdded([finding]), .selection([finding.id]), .paired(hostKey: Data([1, 2, 3])), .refused("old")]

        for command in commands {
            #expect(try JSONDecoder().decode(RemoteCommand.self, from: JSONEncoder().encode(command)) == command)
        }
        for update in updates {
            #expect(try JSONDecoder().decode(RemoteUpdate.self, from: JSONEncoder().encode(update)) == update)
        }
    }

    @Test func aPairingCodeAlwaysDerivesTheSameKey() {
        #expect(RemoteKey.pairing(code: "123456") == RemoteKey.pairing(code: "123456"))
        #expect(RemoteKey.pairing(code: "123456") != RemoteKey.pairing(code: "123457"))
        #expect(RemoteKey.pairing(code: "123456").secret.count == 32)
    }

    @Test func aServiceRecognisesOnlyTheCurrentHostKey() {
        let secret = RemoteKey.randomSecret()
        let service = RemoteService(name: "Mac", macID: "id", hostKeyFingerprint: RemoteKey.fingerprint(of: secret), pairingOpen: false)
        #expect(service.knows(secret))
        #expect(!service.knows(RemoteKey.randomSecret()))
        #expect(RemoteService(name: "Mac", txtRecord: service.txtRecord) == service)
    }

    @Test func pairingCodesAreSixDigits() {
        for _ in 0..<50 {
            #expect(RemoteKey.randomPairingCode().wholeMatch(of: /\d{6}/) != nil)
        }
    }
}

@Suite(.timeLimit(.minutes(1))) struct RemoteConnectionTests {
    private static let hostSecret = RemoteKey.randomSecret()

    private func listen(_ keys: [RemoteKey]) async throws -> (RemoteListener, NWEndpoint) {
        let listener = try RemoteListener(keys: keys, advertising: nil)
        let port = try await listener.start()
        return (listener, .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!))
    }

    private func echo(on listener: RemoteListener) -> Task<[RemoteCommand], Never> {
        Task {
            var heard: [RemoteCommand] = []
            for await host in listener.connections {
                do {
                    for try await command in host.messages {
                        heard.append(command)
                        host.send(.refused("echo"))
                    }
                } catch {}
                return heard
            }
            return heard
        }
    }

    @Test func aPhoneWithTheRightCodeIsHeard() async throws {
        let (listener, endpoint) = try await listen([.pairing(code: "424242")])
        defer { listener.stop() }
        let heard = echo(on: listener)

        let phone = PhoneConnection(to: endpoint, key: .pairing(code: "424242"))
        phone.send(.hello(version: RemoteProtocol.version, deviceName: "Test iPhone", pairing: true))
        var reply: RemoteUpdate?
        for try await update in phone.messages { reply = update; break }
        phone.close()

        #expect(reply == .refused("echo"))
        #expect(await heard.value == [.hello(version: RemoteProtocol.version, deviceName: "Test iPhone", pairing: true)])
    }

    @Test func aPairedPhoneConnectsWhilePairingIsOpen() async throws {
        let (listener, endpoint) = try await listen([.pairing(code: "111111"), .host(secret: Self.hostSecret)])
        defer { listener.stop() }
        let heard = echo(on: listener)

        let phone = PhoneConnection(to: endpoint, key: .host(secret: Self.hostSecret))
        phone.send(.scan)
        var reply: RemoteUpdate?
        for try await update in phone.messages { reply = update; break }
        phone.close()

        #expect(reply == .refused("echo"))
        #expect(await heard.value == [.scan])
    }

    @Test func aWrongCodeNeverReachesTheMac() async throws {
        let (listener, endpoint) = try await listen([.pairing(code: "424242")])
        defer { listener.stop() }
        let heard = echo(on: listener)

        let phone = PhoneConnection(to: endpoint, key: .pairing(code: "000000"))
        phone.send(.scan)
        await #expect(throws: (any Error).self) {
            for try await _ in phone.messages {}
        }
        #expect(await heard.value.isEmpty)
    }
}
