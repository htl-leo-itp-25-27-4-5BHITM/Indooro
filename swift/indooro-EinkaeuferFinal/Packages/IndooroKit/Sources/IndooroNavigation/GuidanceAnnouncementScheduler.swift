import Foundation

/// Spaces spoken guidance announcements in time and defers them while another announcement is active
/// (change add-ios-guidance-banner-ui, design D2). Composes `GuidanceAnnouncementPolicy`; time is injected.
public struct GuidanceAnnouncementScheduler: Equatable, Sendable {
    public let minIntervalSeconds: Double

    private var policy: GuidanceAnnouncementPolicy
    private var pending: GuidanceInstruction?
    private var lastSpokenAtSeconds: Double?
    private var lastSeenSeconds: Double?

    public init(minIntervalSeconds: Double = 4.0 /* provisional */, policy: GuidanceAnnouncementPolicy = GuidanceAnnouncementPolicy()) {
        self.minIntervalSeconds = minIntervalSeconds
        self.policy = policy
    }

    /// Stores the newest instruction (replacing any pending one) and evaluates.
    public mutating func submit(_ instruction: GuidanceInstruction, nowSeconds: Double, isBlocked: Bool) -> String? {
        guard nowSeconds.isFinite else { return nil }
        pending = instruction
        return evaluate(nowSeconds: nowSeconds, isBlocked: isBlocked)
    }

    /// Evaluates the pending instruction only.
    public mutating func poll(nowSeconds: Double, isBlocked: Bool) -> String? {
        guard nowSeconds.isFinite else { return nil }
        return evaluate(nowSeconds: nowSeconds, isBlocked: isBlocked)
    }

    /// Clears pending instruction, last spoken time and policy memory (route change).
    public mutating func reset() {
        pending = nil
        lastSpokenAtSeconds = nil
        lastSeenSeconds = nil
        policy.reset()
    }

    /// Time at which a pending instruction may be spoken; nil when nothing is pending or it may be spoken now.
    public var nextDueSeconds: Double? {
        guard pending != nil, let last = lastSpokenAtSeconds else { return nil }
        let due = last + minIntervalSeconds
        if let seen = lastSeenSeconds, seen >= due { return nil }
        return due
    }

    private mutating func evaluate(nowSeconds: Double, isBlocked: Bool) -> String? {
        lastSeenSeconds = nowSeconds
        guard let instruction = pending else { return nil }
        if isBlocked { return nil }
        if let last = lastSpokenAtSeconds, nowSeconds - last < minIntervalSeconds { return nil }
        pending = nil
        guard policy.shouldAnnounce(instruction) else { return nil }
        lastSpokenAtSeconds = nowSeconds
        return instruction.accessibilityLabel
    }
}
