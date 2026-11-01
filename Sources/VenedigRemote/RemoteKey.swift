import CryptoKit
import Foundation
import Network

public struct RemoteKey: Sendable, Equatable {
    public let identity: String
    public let secret: Data

    public init(identity: String, secret: Data) {
        self.identity = identity
        self.secret = secret
    }

    public static let pairingIdentity = "venedig-pair"
    public static let hostIdentity = "venedig-host"

    public static func pairing(code: String) -> RemoteKey {
        let mac = HMAC<SHA256>.authenticationCode(for: Data(pairingIdentity.utf8), using: SymmetricKey(data: Data(code.utf8)))
        return RemoteKey(identity: pairingIdentity, secret: Data(mac))
    }

    public static func host(secret: Data) -> RemoteKey {
        RemoteKey(identity: hostIdentity, secret: secret)
    }

    public static func randomSecret() -> Data {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }

    public static func fingerprint(of secret: Data) -> String {
        SHA256.hash(data: secret).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    public static func randomPairingCode() -> String {
        String(format: "%06d", Int.random(in: 0..<1_000_000))
    }
}

extension NWParameters {
    // ECDHE_PSK keeps a captured pairing handshake from being brute-forced offline against the 6-digit code;
    // Network.framework offers PSK suites only up to TLS 1.2.
    static func venedig(keys: [RemoteKey]) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let sec = tls.securityProtocolOptions
        for key in keys {
            sec_protocol_options_add_pre_shared_key(sec, key.secret.dispatchData, Data(key.identity.utf8).dispatchData)
        }
        sec_protocol_options_append_tls_ciphersuite(sec, tls_ciphersuite_t(rawValue: UInt16(TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256))!)
        sec_protocol_options_set_min_tls_protocol_version(sec, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(sec, .TLSv12)

        let tcp = NWProtocolTCP.Options()
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 10

        return NWParameters(tls: tls, tcp: tcp)
    }
}

private extension Data {
    var dispatchData: __DispatchData {
        withUnsafeBytes { DispatchData(bytes: $0) } as __DispatchData
    }
}
