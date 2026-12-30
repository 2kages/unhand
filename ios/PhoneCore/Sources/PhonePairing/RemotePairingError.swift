// Ported from idevice 0.1.69, src/remote_pairing/errors.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).

/// What went wrong while pairing, where a caller may have to tell it apart. Everything else is a `Failure`.
public enum RemotePairingError: Error, Equatable, CustomStringConvertible, Sendable {
    case unknownTlv(UInt8)
    case malformedTlv
    case pairingRejected(String)
    /// The phone does not know this pairing (any more).
    case pairVerifyFailed
    case srpAuthFailed
    case chachaEncryption

    public var description: String {
        switch self {
        case .unknownTlv(let type): "Unknown TLV: \(type)"
        case .malformedTlv: "Malformed TLV"
        case .pairingRejected(let why): "Pairing rejected: \(why)"
        case .pairVerifyFailed: "Pair verify failed"
        case .srpAuthFailed: "SRP auth failed"
        case .chachaEncryption: "Chacha encryption error"
        }
    }
}
