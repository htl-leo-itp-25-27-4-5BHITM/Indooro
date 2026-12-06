import Foundation
#if canImport(simd)
import simd
#endif

extension PositioningStrategyID {
    /// Discrete Bayes filter over the walkable cells (change `add-grid-bayes-position-estimator`). Candidate behind a
    /// flag, never the default.
    public static let gridBayes = PositioningStrategyID(rawValue: "gridBayes")
}

/// Adapter of the grid Bayes filter to `PositionEstimating`: buffers observations, runs one Bayes step per epoch
/// (design D6) and converts the read-out. Same threading rule as the filter (one serial context, not the main thread).
extension GridBayesEstimator: PositionEstimating {
    public var id: PositioningStrategyID { .gridBayes }

    /// Builds the model of the context (walkable cells and blocking element ids from `layoutElements`, beacons with the
    /// reference order of design D9, the radio profile) through the shared cache. Throws a `GridBayesModel.BuildError`
    /// when the layout has no walkable cell or no beacon lies inside the grid.
    public convenience init(context: PositioningStrategyContext, cache: GridBayesModelCache = .shared) throws {
        let config = context.config.gridBayes
        let model = try Self.makeModel(context: context, cache: cache)
        self.init(model: model, config: config, profile: context.radioProfile)
    }

    static func makeModel(context: PositioningStrategyContext, cache: GridBayesModelCache) throws -> GridBayesModel {
        let grid = GridBayesGrid(
            gridWidth: Int(context.bounds.width.rounded(.down)),
            gridHeight: Int(context.bounds.height.rounded(.down)),
            elements: context.layoutElements
        )
        let profile = context.radioProfile
        let beacons = context.beacons.map { beacon in
            GridBayesModel.Beacon(
                name: beacon.name, x: Double(beacon.point.x), y: Double(beacon.point.y),
                referenceRSSIDBm: GridBayesReference.select(
                    registry: context.referenceRSSI[beacon.name],
                    frameByte: nil,
                    profileBeacon: profile.perBeaconMeasuredPowerDbm[beacon.name],
                    profileDefault: profile.referenceRSSIDBm
                )
            )
        }
        let model = try cache.model(grid: grid, beacons: beacons, profile: profile, config: context.config.gridBayes)
        if model.beacons.isEmpty { throw GridBayesModel.BuildError.noBeacons }
        return model
    }

    public func observe(_ observation: BeaconObservation) {
        pendingObservations.append((beacon: observation.beacon, rssi: Double(observation.rssi)))
    }

    /// Step and heading are accepted and have no effect in this change (hook of the prediction step).
    public func observe(_ motion: MotionObservation) {}

    public func estimate(at time: TimeInterval) -> PositionEstimate {
        runEpochIfDue(at: time)
        guard let out = output else {
            return PositionEstimate(t: time, strategy: id, display: .unknown, parametersOrigin: profile.origin)
        }
        let point = SIMD2<Float>(Float(out.pointX), Float(out.pointY))
        let age = lastHeardTime.map { max(time - $0, 0) }
        let display: PositionDisplay
        var held = false
        if let age, age < Self.holdSeconds {
            if out.heardCount > 0 {
                display = .live(point)
            } else {
                display = .lastKnown(point, ageSeconds: age)
                held = true
            }
        } else {
            display = .unknown
            held = true
        }
        return PositionEstimate(
            t: time,
            strategy: id,
            point: point,
            rawPoint: SIMD2<Float>(Float(out.meanX), Float(out.meanY)),
            confidence: Float(out.confidence),
            spreadMeters: Float(out.spreadRadiusMeters),
            aisleID: out.aisleLabel > 0 ? model.grid.aisleIDs[out.aisleLabel - 1] : nil,
            aisleProbability: Float(out.aisleProbability),
            beaconsUsed: out.heardCount,
            wasHeld: held,
            display: display,
            parametersOrigin: profile.origin
        )
    }

    public func calibrate(to point: SIMD2<Float>, at time: TimeInterval) -> SIMD2<Float> {
        pendingObservations.removeAll()
        reset(to: (Double(point.x), Double(point.y)), at: time)
        guard let out = output else { return point }
        return SIMD2<Float>(Float(out.pointX), Float(out.pointY))
    }

    /// New graph, bounds, beacons or configuration: the filter restarts uniform on the new model. When the new context
    /// cannot be built (no walkable cell, no beacon) the previous model stays.
    public func reconfigure(_ context: PositioningStrategyContext) {
        guard let next = try? Self.makeModel(context: context, cache: .shared) else { return }
        rebuild(model: next, config: context.config.gridBayes, profile: context.radioProfile)
    }

    public func reset() {
        pendingObservations.removeAll()
        reset(to: nil, at: nil)
    }

    private static let holdSeconds: TimeInterval = BeaconPositioningConfig().positionHoldSeconds

    /// Epoch rule (D6): the first update after init or reset waits for an epoch with at least one valid observation;
    /// later updates run once `epochSeconds` have elapsed, also without observations.
    private func runEpochIfDue(at time: TimeInterval) {
        if let last = lastUpdateTime {
            guard time - last >= config.epochSeconds - GridBayesConfig.timeSlack else { return }
        } else {
            let hasValid = pendingObservations.contains {
                $0.rssi.isFinite && config.validRSSIRange.contains($0.rssi) && model.beaconIndex[$0.beacon] != nil
            }
            guard hasValid else {
                // Nothing usable yet: the buffer must not grow without bound; invalid values are counted as dropped.
                droppedObservations += pendingObservations.filter { !($0.rssi.isFinite && config.validRSSIRange.contains($0.rssi)) }.count
                pendingObservations.removeAll()
                return
            }
        }
        let batch = pendingObservations
        pendingObservations.removeAll()
        step(t: time, observations: batch)
    }
}
