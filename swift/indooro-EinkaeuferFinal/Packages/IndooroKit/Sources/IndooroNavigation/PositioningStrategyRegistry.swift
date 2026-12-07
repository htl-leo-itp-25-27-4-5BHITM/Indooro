import Foundation

public enum PositioningStrategyError: Error, Equatable, CustomStringConvertible {
    case unknown(id: String, known: [String])

    public var description: String {
        switch self {
        case .unknown(let id, let known):
            return "unknown positioning strategy \(id); known: \(known.joined(separator: ", "))"
        }
    }
}

/// A set of creatable strategies. Production code uses `PositioningStrategyRegistry.shared`; tests build their own
/// instance and register further strategies there, so nothing half-built ever reaches the production registry.
public final class PositioningStrategyRegistryInstance {
    public typealias Factory = (PositioningStrategyContext, BeaconMeasurementStore?) throws -> any PositionEstimating

    private struct Entry {
        var label: String
        var appSelectable: Bool
        var factory: Factory
    }

    private var entries: [PositioningStrategyID: Entry] = [:]
    private var order: [PositioningStrategyID] = []
    private let frozen: Bool

    /// Instance with the production strategies (`trilateration`, reference-only `weightedCentroid`).
    public init() {
        frozen = false
        registerProduction()
    }

    init(frozen: Bool) {
        self.frozen = frozen
        registerProduction()
    }

    private func registerProduction() {
        add(.trilateration, label: "Trilateration (aktuelle App-Pipeline)", appSelectable: true) { context, store in
            TrilaterationStrategy(context: context, store: store)
        }
        add(.weightedCentroid, label: "Gewichteter Schwerpunkt (Referenz)", appSelectable: false) { context, _ in
            WeightedCentroidStrategy(context: context)
        }
        // Candidate behind a flag (`add-grid-bayes-position-estimator`). Selectable in the app, but never the default:
        // the app picks it only via the DEBUG settings entry, `INDOORO_POSITIONING_STRATEGY` (DEBUG) or Info.plist.
        add(.gridBayes, label: "Gitter-Bayes (Test)", appSelectable: true) { context, _ in
            try GridBayesEstimator(context: context)
        }
    }

    private func add(_ id: PositioningStrategyID, label: String, appSelectable: Bool, factory: @escaping Factory) {
        if entries[id] == nil { order.append(id) }
        entries[id] = Entry(label: label, appSelectable: appSelectable, factory: factory)
    }

    /// Test hook: adds or replaces a strategy. The shared production registry is frozen.
    public func register(
        _ id: PositioningStrategyID,
        label: String,
        appSelectable: Bool = false,
        factory: @escaping (PositioningStrategyContext) -> any PositionEstimating
    ) {
        precondition(!frozen, "the production registry cannot be changed")
        add(id, label: label, appSelectable: appSelectable) { context, _ in factory(context) }
    }

    /// Exactly the ids `make` can create, in registration order.
    public var availableIDs: [PositioningStrategyID] { order }

    /// The ids the app may run (reference strategies are excluded).
    public var appSelectableIDs: [PositioningStrategyID] { order.filter { entries[$0]?.appSelectable == true } }

    public func label(for id: PositioningStrategyID) -> String? { entries[id]?.label }

    /// `store`: a long-lived measurement store that the strategy should keep using (only `trilateration` uses it).
    public func make(
        id: PositioningStrategyID,
        context: PositioningStrategyContext,
        store: BeaconMeasurementStore? = nil
    ) throws -> any PositionEstimating {
        guard let entry = entries[id] else {
            throw PositioningStrategyError.unknown(id: id.rawValue, known: order.map(\.rawValue))
        }
        return try entry.factory(context, store)
    }
}

/// The production registry.
public enum PositioningStrategyRegistry {
    public static let shared = PositioningStrategyRegistryInstance(frozen: true)

    public static var availableIDs: [PositioningStrategyID] { shared.availableIDs }

    public static func make(
        id: PositioningStrategyID,
        context: PositioningStrategyContext,
        store: BeaconMeasurementStore? = nil
    ) throws -> any PositionEstimating {
        try shared.make(id: id, context: context, store: store)
    }
}
