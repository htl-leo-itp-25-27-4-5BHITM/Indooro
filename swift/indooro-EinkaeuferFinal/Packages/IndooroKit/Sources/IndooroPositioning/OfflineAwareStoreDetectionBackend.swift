import Foundation
import IndooroModels
import IndooroNetworking
import IndooroOfflinePackage

/// `StoreDetectionBackend` that asks the server first and uses the verified stored packages only when the server
/// could not answer (add-ios-offline-store-detection-from-stored-packages, design D6). The decision logic is the
/// portable `OfflineStoreDetectionFallback`; this type only maps `BeaconIdentity` and `APIError`.
public struct OfflineAwareStoreDetectionBackend: StoreDetectionBackend {
    private let online: any StoreDetectionBackend
    private let fallback: OfflineStoreDetectionFallback

    /// - Parameters:
    ///   - index: the current index of the stored packages; read at each lookup so a rebuilt index is picked up.
    ///   - now: clock for the age check of the packages.
    public init(online: any StoreDetectionBackend,
                index: @escaping @Sendable () -> OfflineBeaconIndex,
                now: @escaping @Sendable () -> Date = { Date() },
                deadline: TimeInterval = OfflineStoreDetectionFallback.provisionalDeadline,
                sleep: (@Sendable (TimeInterval) async throws -> Void)? = nil) {
        self.online = online
        let onlineLookup: OfflineStoreDetectionFallback.Online = { key in
            try await online.store(for: Self.identity(key))
        }
        let offlineLookup: OfflineStoreDetectionFallback.Offline = { key in
            guard case .match(let match) = index().resolve(key, now: now()) else { return nil }
            return match.response
        }
        let uuids: @Sendable () -> Set<UUID> = { index().detectionUUIDs(now: now()) }
        if let sleep {
            fallback = OfflineStoreDetectionFallback(online: onlineLookup, offline: offlineLookup, offlineUUIDs: uuids,
                                                     isConnectivityFailure: Self.isConnectivityFailure, deadline: deadline, sleep: sleep)
        } else {
            fallback = OfflineStoreDetectionFallback(online: onlineLookup, offline: offlineLookup, offlineUUIDs: uuids,
                                                     isConnectivityFailure: Self.isConnectivityFailure, deadline: deadline)
        }
    }

    public func store(for identity: BeaconIdentity) async throws -> StoreByBeaconResponse? {
        try await fallback.lookup(Self.key(identity))
    }

    public func detectionUUIDs() async throws -> Set<UUID> {
        try await fallback.detectionUUIDs(online: { try await online.detectionUUIDs() })
    }

    static func key(_ identity: BeaconIdentity) -> OfflineBeaconKey {
        OfflineBeaconKey(uuid: identity.uuid, major: identity.major, minor: identity.minor)
    }

    static func identity(_ key: OfflineBeaconKey) -> BeaconIdentity {
        BeaconIdentity(uuid: key.uuid, major: key.major, minor: key.minor)
    }

    /// Same classes as the offline catalogue search of EP-74: no connection, timeout and other transport failures,
    /// HTTP 502, 503, 504. Not an answer (404 is turned into `nil` by `APIStoreDetectionBackend`), not 400 or 409,
    /// not a decoding error, not a cancellation.
    static func isConnectivityFailure(_ error: Error) -> Bool {
        guard let apiError = error as? APIError else { return false }
        switch apiError {
        case .offline, .transport: return true
        case .http(let status, _): return [502, 503, 504].contains(status)
        case .decoding, .cancelled: return false
        }
    }
}
