import Foundation

/// Pure schedule (design D10): at least 15 minutes between checks of one store, and not before `Retry-After`
/// after a 503. A 503 does not restart the 15 minute interval; it only adds its own wait.
public struct OfflineSyncSchedule: Sendable {
    public static let minimumInterval: TimeInterval = 15 * 60

    private var lastCheck: [UUID: Date] = [:]
    private var blockedUntil: [UUID: Date] = [:]

    public init() {}

    public func isAllowed(storeID: UUID, at now: Date) -> Bool {
        if let until = blockedUntil[storeID], now < until { return false }
        if let last = lastCheck[storeID], now.timeIntervalSince(last) < Self.minimumInterval { return false }
        return true
    }

    public mutating func record(storeID: UUID, outcome: OfflineSyncOutcome, at now: Date) {
        if case .serverBusy(let retryAfter) = outcome {
            blockedUntil[storeID] = now.addingTimeInterval(max(0, retryAfter))
        } else {
            lastCheck[storeID] = now
            blockedUntil[storeID] = nil
        }
    }

    public mutating func forget(storeID: UUID) {
        lastCheck[storeID] = nil
        blockedUntil[storeID] = nil
    }
}
