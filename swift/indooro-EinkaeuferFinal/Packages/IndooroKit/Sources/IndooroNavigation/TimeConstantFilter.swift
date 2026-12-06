import Foundation

/// Which per-beacon distance filter the measurement store applies (`BeaconPositioningConfig.filterKind`).
public enum BeaconFilterKind: String, Sendable, Equatable, CaseIterable {
    /// First-order low-pass with a time constant: the step response depends on elapsed time, not on callback rate.
    case timeConstant
    /// Legacy fixed-gain Kalman filter (process noise 0.02, measurement noise 4.0), kept for A/B replay.
    case kalman
}

/// First-order low-pass with a time constant (fix-positioning-pipeline-defects D4).
///
/// `update(z, t)`: the first sample initialises the state; later `K = 1 - exp(-dt / tau)` with `dt` clamped to
/// `0...maxDt` (the stale age), `s += K (z - s)`. Rate independent: one update with `dt = 2 tau` and two updates with
/// `dt = tau` reach the same value for a constant input. Pure, deterministic, no Foundation beyond `exp`.
struct TimeConstantFilter {
    let tau: TimeInterval
    let maxDt: TimeInterval
    private(set) var value: Double?
    private var lastTime: TimeInterval?

    init(tau: TimeInterval, maxDt: TimeInterval) {
        self.tau = tau
        self.maxDt = maxDt
    }

    var isInitialized: Bool { value != nil }

    @discardableResult
    mutating func update(_ measurement: Double, at time: TimeInterval) -> Double {
        guard let state = value, let previous = lastTime else {
            value = measurement
            lastTime = time
            return measurement
        }
        let dt = min(maxDt, max(0, time - previous))
        let gain = tau > 0 ? 1 - exp(-dt / tau) : 1
        let next = state + gain * (measurement - state)
        value = next
        lastTime = time
        return next
    }

    mutating func reset() {
        value = nil
        lastTime = nil
    }
}
