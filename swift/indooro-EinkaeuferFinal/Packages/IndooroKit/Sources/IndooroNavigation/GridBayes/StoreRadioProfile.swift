import Foundation

/// Where the radio parameters of an estimate come from. While a store has no fitted profile every estimate and every
/// report carries `assumedDefaults`, so a report can never be mistaken for a fitted store.
public enum ParametersOrigin: String, Codable, Sendable, Equatable {
    /// Documented defaults, none measured by the team (provisional).
    case assumedDefaults
    /// Values written by the commissioning walk (`add-store-commissioning-walk`).
    case commissioningFit
}

/// Store physics of the grid Bayes estimator. The defaults are assumptions (class ASM/LIT/EXT per
/// `docs/engineering/research/beacon-signal/PARAMETERS.md`), none is a measurement of the team; every default is
/// provisional until the commissioning walk exists.
public struct StoreRadioProfile: Equatable, Sendable {
    /// Reference RSSI at 1 m in dBm. LIT/ASM, provisional: iBKS105 table gives about -66 to -68 at -12 dBm TX; the
    /// TX power of the Indooro beacons is unknown.
    public var referenceRSSIDBm: Double = -65
    /// Path-loss exponent. LIT+EXT, provisional: UJI fit 2.25 to 2.64.
    public var pathLossExponent: Double = 2.3
    /// Loss per distinct blocking element on the line of sight. ASM, provisional: no supermarket measurement exists.
    public var shelfLossDBPerElement: Double = 3.0
    /// Cap of the shelf loss. ASM, provisional.
    public var maxShelfLossDB: Double = 24.0
    /// Reference RSSI per beacon name (profile level, order 3 of the reference selection).
    public var perBeaconMeasuredPowerDbm: [String: Double] = [:]
    /// Additive offset per beacon name in dB (default 0).
    public var perBeaconOffsetDB: [String: Double] = [:]
    public var origin: ParametersOrigin = .assumedDefaults
    public var fittedFromReportID: String?
    public var version: Int = 1

    public init() {}

    public static let assumedDefaults = StoreRadioProfile()
}

/// Algorithm constants of the grid Bayes estimator (`StabilizedNavigationConfig.gridBayes`). All values are
/// provisional assumptions (class ASM unless noted); acceptance is relative to `trilateration` on the benchmark.
public struct GridBayesConfig: Equatable, Sendable {
    public init() {}

    /// Common RSSI offset hypotheses in dB, ascending (-24 ... +24 step 3). ASM.
    public var offsetsDB: [Double] = stride(from: -24.0, through: 24.0, by: 3.0).map { $0 }
    /// Mixing of neighbouring offset hypotheses per update (reflecting edges). ASM, as in the prototype.
    public var offsetDiffusion: Double = 0.002
    /// Walking speed bound of prediction and read-out in m/s. ASM.
    public var walkingSpeedMps: Double = 1.3
    /// Standard deviation of heard beacons in dB. ASM, deliberately above the 6.1 dB total fading because consecutive
    /// epochs are correlated.
    public var sigmaDB: Double = 7.0
    /// Receiver sensitivity in dBm. LIT.
    public var detectionThresholdDBm: Double = -95
    /// Standard deviation of the censored term in dB. ASM.
    public var missSigmaDB: Double = 6.0
    /// Weight of the censored term for silent beacons (silence has more causes than distance). ASM; the prototype
    /// class default is 0.3, the sprint experiments used 1.0.
    public var missWeight: Double = 1.0
    /// Probability floor mixed into the posterior after every update. ASM.
    public var floorProbability: Double = 1e-4
    /// Standard deviation in metres of the seed of `reset(to:)`. ASM.
    public var seedSigmaMeters: Double = 1.5
    /// Radius in metres of the confidence mass. ASM.
    public var confidenceRadiusMeters: Double = 3.0
    /// Strength of the pull of the belief maximum in the point read-out. ASM.
    public var pullStrength: Double = 4.0
    /// Epoch length in seconds (ranging cadence). ASM.
    public var epochSeconds: TimeInterval = 1.0
    /// Near-field clamp of the distance in metres. ASM.
    public var nearFieldMeters: Double = 0.3
    /// RSSI values outside this range (or not finite) are dropped and counted.
    public var validRSSIRange: ClosedRange<Double> = -110 ... -20
    /// Seconds of successive fresh contradictory updates before a marked relocalisation. ASM, provisional.
    public var relocalisationSeconds: TimeInterval = 5.0
    /// Posterior mass outside the reachable set that counts as contradictory. ASM, provisional.
    public var relocalisationMass: Double = 0.8

    /// Slack in seconds for epoch and reachability comparisons, so that the result does not depend on the rounding of
    /// the platform math (Glibc vs Darwin) at exact bounds.
    static let timeSlack = 1e-9
}

/// Input of the prediction step that this change accepts and ignores (hook for `improve-positioning-with-motion`).
public struct GridBayesMotionHint: Equatable, Sendable {
    public var steps: Int
    public var headingDegrees: Double?
    public var standing: Bool

    public init(steps: Int = 0, headingDegrees: Double? = nil, standing: Bool = false) {
        self.steps = steps
        self.headingDegrees = headingDegrees
        self.standing = standing
    }
}

/// Reference RSSI at 1 m per beacon (design D9): layout or registry `measuredPowerDbm`, then the latest valid
/// measured-power byte of a received frame, then the profile value of the beacon, then the profile default.
public enum GridBayesReference {
    public static func select(
        registry: Double?,
        frameByte: Int?,
        profileBeacon: Double?,
        profileDefault: Double
    ) -> Double {
        if let registry, registry.isFinite, ReferenceRSSI.isValidMeasuredPower(Int(registry.rounded())) { return registry }
        if let frameByte, ReferenceRSSI.isValidMeasuredPower(frameByte) { return Double(frameByte) }
        if let profileBeacon, profileBeacon.isFinite { return profileBeacon }
        return profileDefault
    }
}
