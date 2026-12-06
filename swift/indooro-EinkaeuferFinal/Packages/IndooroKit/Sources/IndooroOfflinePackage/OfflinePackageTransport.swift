import Foundation

public enum OfflineTransportError: Error, Equatable, Sendable {
    /// HTTP 404: no package for the store, the store is gone or the part is unknown.
    case notFound
    /// HTTP 503; `retryAfter` in seconds when the server sent `Retry-After`.
    case serverBusy(retryAfter: TimeInterval?)
    /// No connection, timeout or similar connectivity failure.
    case offline
    case other(String)
}

/// Raw bytes of the two routes. Retries are owned by the sync engine, not by the transport.
public protocol OfflinePackageTransport: Sendable {
    func manifest(storeID: UUID) async throws -> Data
    func part(storeID: UUID, part: OfflinePart) async throws -> Data
}
