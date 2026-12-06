import Foundation

/// One beacon reading already resolved to a store by the existing lookup.
/// `beaconKey` is opaque (for example the lookup key); the tracker never interprets it.
public struct StoreEntryObservation: Equatable, Sendable {
    public let storeId: UUID
    public let beaconKey: String
    public let rssi: Int
    public let timestamp: TimeInterval

    public init(storeId: UUID, beaconKey: String, rssi: Int, timestamp: TimeInterval) {
        self.storeId = storeId
        self.beaconKey = beaconKey
        self.rssi = rssi
        self.timestamp = timestamp
    }
}

public enum StoreEntryDecision: Equatable, Sendable {
    case none
    case entered(UUID)
    case switched(from: UUID, to: UUID)
    case left(UUID)
    case suggested(UUID)
}

/// Pure, deterministic store entry decision (EP-73). Foundation only: no timers, no I/O, no wall clock;
/// time is passed in. Readings live in memory only and are dropped after `confirmWindowSeconds`.
public struct StoreEntryTracker {
    public private(set) var config: StoreEntryConfig
    public private(set) var currentStoreId: UUID?
    public private(set) var pinnedStoreId: UUID?

    private var readings: [UUID: [(time: TimeInterval, rssi: Int)]] = [:]
    private var lastHeard: [UUID: TimeInterval] = [:]
    private var suggested: Set<UUID> = []
    private var newestTime: TimeInterval?

    public init(config: StoreEntryConfig = StoreEntryConfig()) {
        self.config = config
    }

    public mutating func observe(_ o: StoreEntryObservation) -> StoreEntryDecision {
        guard o.rssi < 0, o.timestamp.isFinite else { return .none }
        let t = advance(to: o.timestamp)
        readings[o.storeId, default: []].append((t, o.rssi))
        lastHeard[o.storeId] = t
        pruneReadings(now: t)
        return decide(now: t)
    }

    /// Reports `left` once the current store has been silent for `leaveAfterSilenceSeconds`.
    public mutating func tick(now: TimeInterval) -> StoreEntryDecision {
        guard now.isFinite else { return .none }
        let t = advance(to: now)
        pruneReadings(now: t)
        guard let current = currentStoreId else { return .none }
        guard let heard = lastHeard[current] else {
            // A pinned store has no readings yet: the silence clock starts at the first tick that sees it.
            lastHeard[current] = t
            return .none
        }
        guard pinnedStoreId == nil else { return .none }
        guard t - heard >= config.leaveAfterSilenceSeconds else { return .none }
        currentStoreId = nil
        readings[current] = nil
        lastHeard[current] = nil
        return .left(current)
    }

    /// Manual choice: the store becomes current and is never replaced or left by detection.
    /// `nil` unpins and keeps the store as current.
    public mutating func pin(_ storeId: UUID?) {
        if storeId != pinnedStoreId { suggested.removeAll() }
        pinnedStoreId = storeId
        if let storeId {
            // A store that becomes current by the pin gets a fresh silence clock; a stale reading from
            // before must not make it look silent. Without any clock yet, the first tick starts it.
            if storeId != currentStoreId { lastHeard[storeId] = newestTime }
            currentStoreId = storeId
        }
    }

    public mutating func reset() {
        currentStoreId = nil
        pinnedStoreId = nil
        readings = [:]
        lastHeard = [:]
        suggested = []
        newestTime = nil
    }

    // MARK: Internals

    /// Clamps a timestamp that lies before the newest one seen and remembers the newest.
    private mutating func advance(to time: TimeInterval) -> TimeInterval {
        let t = max(time, newestTime ?? time)
        newestTime = t
        return t
    }

    private mutating func pruneReadings(now: TimeInterval) {
        for (id, list) in readings {
            let kept = list.filter { now - $0.time <= config.confirmWindowSeconds }
            readings[id] = kept.isEmpty ? nil : kept
        }
    }

    private func score(_ list: [(time: TimeInterval, rssi: Int)]) -> Double {
        // Summed as Double so an absurd RSSI (for example Int.min) cannot overflow and trap.
        let top = list.map(\.rssi).sorted(by: >).prefix(3).map(Double.init)
        return top.reduce(0, +) / Double(top.count)
    }

    private mutating func decide(now: TimeInterval) -> StoreEntryDecision {
        let scores = readings.mapValues(score)
        let confirmed = scores.filter { id, s in
            (readings[id]?.count ?? 0) >= config.confirmCount && s >= Double(config.enterRSSI)
        }
        // Deterministic order: strongest first, ties by id.
        guard let candidate = confirmed.max(by: { ($0.value, $1.key.uuidString) < ($1.value, $0.key.uuidString) }),
              candidate.key != currentStoreId
        else { return .none }
        let margin = Double(config.rivalMarginDb)
        let rivalBlocks = scores.contains { id, s in id != candidate.key && s > candidate.value - margin }
        guard !rivalBlocks else { return .none }

        if let pinned = pinnedStoreId {
            guard !suggested.contains(candidate.key), candidate.key != pinned else { return .none }
            suggested.insert(candidate.key)
            return .suggested(candidate.key)
        }
        guard let current = currentStoreId else {
            currentStoreId = candidate.key
            return .entered(candidate.key)
        }
        let silentLongEnough = now - (lastHeard[current] ?? now) >= config.switchSilenceSeconds
        let leads = scores[current].map { candidate.value - $0 >= margin } ?? true
        // A current store heard inside the window already passed the rival rule above (leads by the margin).
        guard silentLongEnough || (leads && scores[current] != nil) else { return .none }
        currentStoreId = candidate.key
        readings[current] = nil
        lastHeard[current] = nil
        return .switched(from: current, to: candidate.key)
    }
}
