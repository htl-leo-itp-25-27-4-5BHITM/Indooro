import Foundation

/// Thresholds of the store entry decision (spec `mobile-store-detection`, EP-73).
///
/// Every default below is provisional: the values come from the design of `add-store-entrance-detection`
/// (D2), they are NOT measured and not tuned on a device. Do not cite them as field results.
public struct StoreEntryConfig: Equatable, Sendable {
    /// Readings of one store inside `confirmWindowSeconds` needed to confirm it. Provisional, not measured.
    public var confirmCount: Int
    /// Length of the evidence window in seconds. Provisional, not measured.
    public var confirmWindowSeconds: Double
    /// Minimum score (dBm, mean of the strongest readings) of a confirmed store. Provisional, not measured.
    public var enterRSSI: Int
    /// Another store within this many dB of the candidate (or stronger) blocks a decision. Provisional, not measured.
    public var rivalMarginDb: Int
    /// Silence of the current store after which `left` is reported, in seconds. Provisional, not measured.
    public var leaveAfterSilenceSeconds: Double
    /// Silence of the current store after which another confirmed store may replace it, in seconds.
    /// Provisional, not measured.
    public var switchSilenceSeconds: Double

    public init(
        confirmCount: Int = 3,
        confirmWindowSeconds: Double = 10,
        enterRSSI: Int = -85,
        rivalMarginDb: Int = 6,
        leaveAfterSilenceSeconds: Double = 120,
        switchSilenceSeconds: Double = 30
    ) {
        self.confirmCount = confirmCount
        self.confirmWindowSeconds = confirmWindowSeconds
        self.enterRSSI = enterRSSI
        self.rivalMarginDb = rivalMarginDb
        self.leaveAfterSilenceSeconds = leaveAfterSilenceSeconds
        self.switchSilenceSeconds = switchSilenceSeconds
    }
}
