import Foundation

/// Hash seam: the default is the pure implementation; the Apple app may inject CryptoKit later (design D3).
public protocol OfflineHasher: Sendable {
    func hex(of data: Data) -> String
}

public struct PureOfflineHasher: OfflineHasher {
    public init() {}
    public func hex(of data: Data) -> String { OfflineSHA256.hex(of: data) }
}
