import Foundation

public enum PositioningStrategyError: Error, Equatable, CustomStringConvertible {
    case unknown(id: PositioningStrategyID, known: [PositioningStrategyID])

    public var description: String {
        switch self {
        case .unknown(let id, let known):
            return "unknown positioning strategy \(id.rawValue); known: \(known.map(\.rawValue).joined(separator: ", "))"
        }
    }
}

/// Registry of strategies. The type of the production registry is `PositioningStrategyRegistry` (static API);
/// `PositioningStrategyRegistryInstance` serves tests that register further strategies.
public struct PositioningStrategyRegistryInstance {
    public struct Entry {
        public var id: PositioningStrategyID
        public var label: String
        /// `false`: only the replay command line and tests may select it, never the app configuration.
        public var appSelectable: Bool
        public var make: (PositioningStrategyContext) -> any PositionEstimating

        public init(
            id: PositioningStrategyID,
            label: String,
            appSelectable: Bool = false,
            make: @escaping (PositioningStrategyContext) -> any PositionEstimating
        ) {
            self.id = id
            self.label = label
            self.appSelectable = appSelectable
            self.make = make
        }
    }

    private var entries: [Entry] = []

    public init() {}

    public mutating func register(_ entry: Entry) {
        entries.removeAll { $0.id == entry.id }
        entries.append(entry)
    }

    /// Registered ids in registration order.
    public var availableIDs: [PositioningStrategyID] { entries.map(\.id) }

    public var appSelectableIDs: [PositioningStrategyID] { entries.filter(\.appSelectable).map(\.id) }

    public func label(for id: PositioningStrategyID) -> String? {
        entries.first { $0.id == id }?.label
    }

    public func isAppSelectable(_ id: PositioningStrategyID) -> Bool {
        entries.first { $0.id == id }?.appSelectable ?? false
    }

    public func make(id: PositioningStrategyID, context: PositioningStrategyContext) throws -> any PositionEstimating {
        guard let entry = entries.first(where: { $0.id == id }) else {
            throw PositioningStrategyError.unknown(id: id, known: availableIDs)
        }
        return entry.make(context)
    }

    /// App-side resolution: unknown ids and reference-only ids fall back to `trilateration`; `message` is the one
    /// log line to write (nil when the configured value is usable or absent).
    public func resolveForApp(
        option: String? = nil,
        environment: [String: String] = [:],
        infoValue: String? = nil,
        debug: Bool
    ) -> (id: PositioningStrategyID, message: String?) {
        let requested = PositioningStrategyID.resolve(option: option, environment: environment, infoValue: infoValue, debug: debug)
        guard let entry = entries.first(where: { $0.id == requested }) else {
            return (.trilateration, "unknown positioning strategy \(requested.rawValue)")
        }
        guard entry.appSelectable else {
            return (.trilateration, "configured positioning strategy \(requested.rawValue) is reference-only")
        }
        return (requested, nil)
    }
}

/// Production registry: `trilateration` (app default) and the benchmark reference `weightedCentroid`.
public enum PositioningStrategyRegistry {
    public static let instance: PositioningStrategyRegistryInstance = {
        var registry = PositioningStrategyRegistryInstance()
        registry.register(.init(
            id: .trilateration,
            label: "Trilateration (App-Pipeline)",
            appSelectable: true,
            make: { TrilaterationStrategy(context: $0) }
        ))
        registry.register(.init(
            id: .weightedCentroid,
            label: "Gewichteter Schwerpunkt (Referenz)",
            appSelectable: false,
            make: { WeightedCentroidStrategy(context: $0) }
        ))
        return registry
    }()

    public static var availableIDs: [PositioningStrategyID] { instance.availableIDs }

    public static func label(for id: PositioningStrategyID) -> String? { instance.label(for: id) }

    public static func make(id: PositioningStrategyID, context: PositioningStrategyContext) throws -> any PositionEstimating {
        try instance.make(id: id, context: context)
    }
}

extension PositioningStrategyID {
    public static let environmentKey = "INDOORO_POSITIONING_STRATEGY"
    public static let infoPlistKey = "IndooroPositioningStrategy"

    /// First non-empty of: command line option, environment variable (only when `debug`), Info.plist value,
    /// else `trilateration`. Whitespace is trimmed; the result is not validated (see `make`).
    public static func resolve(
        option: String? = nil,
        environment: [String: String] = [:],
        infoValue: String? = nil,
        debug: Bool = false
    ) -> PositioningStrategyID {
        let candidates: [String?] = [option, debug ? environment[environmentKey] : nil, infoValue]
        for candidate in candidates {
            if let trimmed = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                return PositioningStrategyID(rawValue: trimmed)
            }
        }
        return .trilateration
    }
}
