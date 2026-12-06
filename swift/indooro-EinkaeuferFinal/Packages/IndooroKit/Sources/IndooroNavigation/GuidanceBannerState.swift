import Foundation

// Pure view state of the guidance banner (change add-ios-guidance-banner-ui). Foundation only, no clock,
// no German text: wording stays in `GuidanceText`.

/// SF Symbol names. The app test checks that each raw value exists in the symbol catalogue.
public enum GuidanceBannerSymbol: String, Equatable, Sendable {
    case turnLeft = "arrow.turn.up.left"
    case turnRight = "arrow.turn.up.right"
    case slightLeft = "arrow.up.left"
    case slightRight = "arrow.up.right"
    case uTurn = "arrow.uturn.down"
    case arrive = "mappin.and.ellipse"
}

public struct GuidanceBannerConfig: Equatable, Sendable {
    /// Below this distance the banner text is emphasised.
    public let imminentMeters: Float
    /// A route that is only an arrival closer than this has nothing to say (matches `GuidanceConfig.minRouteMeters`).
    public let degenerateArriveMeters: Float

    public init(imminentMeters: Float = 3.0 /* provisional */, degenerateArriveMeters: Float = 0.5 /* provisional */) {
        self.imminentMeters = imminentMeters
        self.degenerateArriveMeters = degenerateArriveMeters
    }

    public static let `default` = GuidanceBannerConfig()
}

public struct GuidanceBannerState: Equatable, Sendable {
    public let symbol: GuidanceBannerSymbol
    public let primaryText: String
    public let secondaryText: String?
    public let accessibilityLabel: String
    public let isApproximate: Bool
    public let isImminent: Bool

    public static let accessibilityIdentifier = "guidanceBanner"

    public init(
        symbol: GuidanceBannerSymbol, primaryText: String, secondaryText: String?, accessibilityLabel: String,
        isApproximate: Bool, isImminent: Bool
    ) {
        self.symbol = symbol
        self.primaryText = primaryText
        self.secondaryText = secondaryText
        self.accessibilityLabel = accessibilityLabel
        self.isApproximate = isApproximate
        self.isImminent = isImminent
    }

    public static func make(
        instruction: GuidanceInstruction?, hasActiveRoute: Bool, config: GuidanceBannerConfig = .default
    ) -> GuidanceBannerState? {
        guard hasActiveRoute, let instruction else { return nil }
        if instruction.maneuver == .arrive, instruction.stepIndex == 0,
           instruction.distanceMeters < config.degenerateArriveMeters {
            return nil
        }
        return GuidanceBannerState(
            symbol: symbol(for: instruction.maneuver),
            primaryText: instruction.text,
            secondaryText: instruction.detailText,
            accessibilityLabel: instruction.accessibilityLabel,
            isApproximate: instruction.isApproximate,
            isImminent: instruction.distanceMeters < config.imminentMeters
        )
    }

    static func symbol(for maneuver: GuidanceManeuver) -> GuidanceBannerSymbol {
        switch maneuver {
        case .turn(.left, .slight): return .slightLeft
        case .turn(.left, _): return .turnLeft
        case .turn(.right, .slight): return .slightRight
        case .turn(.right, _): return .turnRight
        case .uTurn: return .uTurn
        case .arrive: return .arrive
        }
    }
}
