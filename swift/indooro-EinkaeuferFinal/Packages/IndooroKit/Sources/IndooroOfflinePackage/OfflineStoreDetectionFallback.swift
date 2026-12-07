import Foundation
import IndooroModels

/// Decision "online first, stored packages only when the server could not answer" (design D6).
/// Pure logic: all effects are injected closures, so the order, the deadline and the failure classes are testable
/// without a network. The mapping from `APIError` to `isConnectivityFailure` lives in the Apple adapter.
public struct OfflineStoreDetectionFallback: Sendable {
    /// Provisional planner's guess, NOT measured and without a source (design D6, open question 4). The endpoint
    /// timeout is 15 s.
    public static let provisionalDeadline: TimeInterval = 4

    public typealias Online = @Sendable (OfflineBeaconKey) async throws -> StoreByBeaconResponse?
    public typealias Offline = @Sendable (OfflineBeaconKey) -> StoreByBeaconResponse?

    private let online: Online
    private let offline: Offline
    private let offlineUUIDs: @Sendable () -> Set<UUID>
    private let isConnectivityFailure: @Sendable (Error) -> Bool
    private let deadline: TimeInterval
    private let sleep: @Sendable (TimeInterval) async throws -> Void

    /// - Parameters:
    ///   - online: the `by-beacon` request; `nil` means HTTP 404 (an answer).
    ///   - offline: resolution from the stored packages; `nil` when they cannot resolve the beacon.
    ///   - isConnectivityFailure: offline, timeout, other transport failure, HTTP 502, 503, 504; nothing else.
    public init(online: @escaping Online, offline: @escaping Offline, offlineUUIDs: @escaping @Sendable () -> Set<UUID>,
                isConnectivityFailure: @escaping @Sendable (Error) -> Bool,
                deadline: TimeInterval = OfflineStoreDetectionFallback.provisionalDeadline,
                sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { seconds in
                    try await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
                }) {
        self.online = online
        self.offline = offline
        self.offlineUUIDs = offlineUUIDs
        self.isConnectivityFailure = isConnectivityFailure
        self.deadline = deadline
        self.sleep = sleep
    }

    private enum Event: Sendable {
        case online(Result<StoreByBeaconResponse?, Error>)
        case deadline
        case timerEnded
    }

    /// An answer of the server (a store or 404) is returned as it is and the stored packages are not consulted.
    /// A connectivity failure, or silence after the deadline, uses the stored packages when they resolve the beacon;
    /// otherwise the original failure is thrown (or the wait goes on), never `nil`: a 404 would clear the store.
    public func lookup(_ key: OfflineBeaconKey) async throws -> StoreByBeaconResponse? {
        let online = self.online
        let task = Task { try await online(key) }
        return try await withTaskCancellationHandler {
            try await withThrowingTaskGroup(of: Event.self) { group in
                group.addTask { .online(await task.result) }
                group.addTask { [deadline, sleep] in
                    do { try await sleep(deadline) } catch { return .timerEnded }
                    return .deadline
                }
                while let event = try await group.next() {
                    switch event {
                    case .online(let result):
                        group.cancelAll()
                        return try settle(result, key: key)
                    case .deadline:
                        if let stored = offline(key) {
                            task.cancel()
                            group.cancelAll()
                            return stored
                        }
                    case .timerEnded:
                        break
                    }
                }
                throw CancellationError()
            }
        } onCancel: {
            task.cancel()
        }
    }

    private func settle(_ result: Result<StoreByBeaconResponse?, Error>, key: OfflineBeaconKey) throws -> StoreByBeaconResponse? {
        switch result {
        case .success(let answer):
            return answer
        case .failure(let error):
            if error is CancellationError || Task.isCancelled { throw error }
            if isConnectivityFailure(error), let stored = offline(key) { return stored }
            throw error
        }
    }

    /// UUIDs for ranging: the online answer wins; a connectivity failure falls back to the stored packages when they
    /// know at least one UUID.
    public func detectionUUIDs(online: @Sendable () async throws -> Set<UUID>) async throws -> Set<UUID> {
        do {
            return try await online()
        } catch {
            guard !(error is CancellationError), !Task.isCancelled, isConnectivityFailure(error) else { throw error }
            let stored = offlineUUIDs()
            guard !stored.isEmpty else { throw error }
            return stored
        }
    }
}
