import Foundation

/// Result of one Bayes update (design D7). Coordinates are metres on the map (cell centre `(cx + 0.5, cy + 0.5)`).
public struct GridBayesOutput: Equatable, Sendable {
    public struct AisleProbability: Equatable, Sendable {
        public var label: Int
        public var id: String
        public var probability: Double
    }

    public var t: TimeInterval
    /// Index of the point cell in `GridBayesModel` order.
    public var cellIndex: Int
    public var pointX: Double
    public var pointY: Double
    public var meanX: Double
    public var meanY: Double
    public var covarianceXX: Double
    public var covarianceXY: Double
    public var covarianceYY: Double
    /// `sqrt(trace(covariance))`.
    public var spreadRadiusMeters: Double
    /// Belief mass within `confidenceRadiusMeters` of the point.
    public var confidence: Double
    /// Aisle label of the point cell (0 = open area) and the belief mass of that aisle (0 for label 0).
    public var aisleLabel: Int
    public var aisleProbability: Double
    /// Belief mass per aisle label, index 0 = cells without aisle; sums to 1.
    public var aisleMass: [Double]
    /// The three most probable aisles (label > 0), descending, ties by lower label.
    public var aisleTop3: [AisleProbability]
    public var openAreaMass: Double
    public var offsetMeanDB: Double
    /// Beacons with a valid observation in this update.
    public var heardCount: Int
    /// True when this read-out moved to the unrestricted winner after sustained contradictory evidence.
    public var relocalised: Bool
    /// Read-out without the reachability rule (what the prototype computes) and its confidence / score margin.
    public var unrestrictedCellIndex: Int
    public var unrestrictedConfidence: Double
    public var unrestrictedMargin: Double
}

/// Discrete Bayes filter over the walkable cells times a common RSSI offset hypothesis (change
/// `add-grid-bayes-position-estimator`, design D2 to D8). Pure Swift, Foundation only, `Double` arithmetic and a fixed
/// iteration order (offsets ascending, cells row-major, beacons by name), so two runs on one platform are bit-identical.
/// Not thread-safe: one serial context calls it, and not the main thread (design D1, D11). The `PositionEstimating`
/// adapter is in `GridBayesEstimator+Strategy.swift`.
public final class GridBayesEstimator {
    public private(set) var model: GridBayesModel
    public private(set) var config: GridBayesConfig
    public private(set) var profile: StoreRadioProfile

    /// Belief `joint[o * cellCount + i]`.
    var joint: [Double]
    private var scratch: [Double]
    private var logLikelihood: [Double]
    /// Observations since the last update (filled by the `PositionEstimating` adapter).
    var pendingObservations: [(beacon: String, rssi: Double)] = []

    public private(set) var degenerateResets = 0
    public internal(set) var droppedObservations = 0
    public private(set) var lastUpdateTime: TimeInterval?
    /// Latest published output; `nil` before the first update with a valid observation after init or reset.
    public private(set) var output: GridBayesOutput?
    public private(set) var lastHeardTime: TimeInterval?

    // Read-out tracker (design D7).
    private var adoptedCell: Int?
    private var adoptedTime: TimeInterval = 0
    private var relocationCell: Int?
    private var relocationStart: TimeInterval = 0
    private var distance: [Int]

    public init(model: GridBayesModel, config: GridBayesConfig = GridBayesConfig(), profile: StoreRadioProfile = .assumedDefaults) {
        precondition(!config.offsetsDB.isEmpty, "at least one offset hypothesis")
        self.model = model
        self.config = config
        self.profile = profile
        let size = config.offsetsDB.count * model.cellCount
        joint = [Double](repeating: 1.0 / Double(size), count: size)
        scratch = [Double](repeating: 0, count: model.cellCount)
        logLikelihood = [Double](repeating: 0, count: size)
        distance = [Int](repeating: -1, count: model.cellCount)
    }

    /// Takes over model, configuration and profile of a new layout; the belief restarts uniform.
    func rebuild(model: GridBayesModel, config: GridBayesConfig, profile: StoreRadioProfile) {
        precondition(!config.offsetsDB.isEmpty, "at least one offset hypothesis")
        self.model = model
        self.config = config
        self.profile = profile
        let size = config.offsetsDB.count * model.cellCount
        joint = [Double](repeating: 1.0 / Double(size), count: size)
        scratch = [Double](repeating: 0, count: model.cellCount)
        logLikelihood = [Double](repeating: 0, count: size)
        distance = [Int](repeating: -1, count: model.cellCount)
        pendingObservations.removeAll()
        reset(to: nil, at: nil)
    }

    public var offsetCount: Int { config.offsetsDB.count }
    public var cellCount: Int { model.cellCount }

    // MARK: - Initialisation and reset (D8)

    /// Uniform belief, or a Gaussian seed of `seedSigmaMeters` around `point` (uniform over the offsets). Clears the last
    /// update time, so the next update applies no prediction. With `time` the seeded read-out is published at once
    /// (manual calibration); without it nothing is published before the first valid observation.
    public func reset(to point: (x: Double, y: Double)? = nil, at time: TimeInterval? = nil) {
        let n = cellCount, o = offsetCount
        if let point {
            let sigma = config.seedSigmaMeters
            for i in 0..<n {
                let dx = model.centreX[i] - point.x, dy = model.centreY[i] - point.y
                scratch[i] = exp(-(dx * dx + dy * dy) / (2 * sigma * sigma))
            }
            var total = 0.0
            for i in 0..<n { total += scratch[i] }
            if total.isFinite, total > 0 {
                for slice in 0..<o {
                    for i in 0..<n { joint[slice * n + i] = scratch[i] / total / Double(o) }
                }
            } else {
                fillUniform()
            }
        } else {
            fillUniform()
        }
        lastUpdateTime = nil
        output = nil
        lastHeardTime = nil
        adoptedCell = nil
        relocationCell = nil
        if point != nil, let time {
            var seeded = readOut(t: time, heard: 0)
            seeded.relocalised = false
            output = seeded
        }
    }

    private func fillUniform() {
        let value = 1.0 / Double(joint.count)
        for index in joint.indices { joint[index] = value }
    }

    // MARK: - Prediction (D4)

    /// Lazy random walk bounded by walking speed and walls, applied to every offset slice. `dt <= 0` changes nothing.
    /// `motion` is accepted and ignored in this change (hook for step and heading input).
    public func predict(dt: TimeInterval, motion: GridBayesMotionHint? = nil) {
        guard dt > 0 else { return }
        let n = cellCount
        let (steps, a) = Self.predictionParameters(dt: dt, speed: config.walkingSpeedMps)
        let stay = 1.0 - 4.0 * a
        model.neighbours.withUnsafeBufferPointer { nb in
            joint.withUnsafeMutableBufferPointer { all in
                scratch.withUnsafeMutableBufferPointer { next in
                    for slice in 0..<offsetCount {
                        let base = slice * n
                        for _ in 0..<steps {
                            for i in 0..<n { next[i] = all[base + i] * stay }
                            for k in 0..<4 {
                                for i in 0..<n {
                                    let target = nb[4 * i + k]
                                    next[target >= 0 ? target : i] += a * all[base + i]
                                }
                            }
                            for i in 0..<n { all[base + i] = next[i] }
                        }
                    }
                }
            }
        }
    }

    /// `steps = max(1, ceil(v * dt / 0.7))` and `a = min(0.2, (v * dt)^2 / (2 * steps))` (design D4).
    static func predictionParameters(dt: TimeInterval, speed: Double) -> (steps: Int, a: Double) {
        let steps = max(1, Int((speed * dt / 0.7).rounded(.up)))
        return (steps, min(0.2, (speed * dt) * (speed * dt) / (2.0 * Double(steps))))
    }

    /// Mixes neighbouring offset slices with reflecting edges (once per update that is not the first).
    func diffuseOffsets() {
        let o = offsetCount
        guard config.offsetDiffusion > 0 else { return }
        let n = cellCount
        let delta = config.offsetDiffusion
        var mixed = [Double](repeating: 0, count: joint.count)
        for slice in 0..<o {
            for i in 0..<n {
                var value = (1 - 2 * delta) * joint[slice * n + i]
                if slice >= 1 { value += delta * joint[(slice - 1) * n + i] }
                if slice + 1 < o { value += delta * joint[(slice + 1) * n + i] }
                if slice == 0 { value += delta * joint[i] }
                if slice == o - 1 { value += delta * joint[slice * n + i] }
                mixed[slice * n + i] = value
            }
        }
        joint = mixed
    }

    // MARK: - Update (D5)

    /// One Bayes epoch at time `t` with the observations of the epoch (name, RSSI in dB). Values that are not finite or
    /// outside `validRSSIRange` are dropped and counted; several values of one beacon are averaged arithmetically in dB;
    /// unknown names are ignored. The first call after init or reset applies no prediction. Returns the read-out of this
    /// update (the unrestricted fields are what the prototype computes); `output` is published once a valid observation
    /// was seen.
    @discardableResult
    public func step(t: TimeInterval, observations: [(beacon: String, rssi: Double)]) -> GridBayesOutput {
        let beaconCount = model.beacons.count
        var sums = [Double](repeating: 0, count: beaconCount)
        var counts = [Int](repeating: 0, count: beaconCount)
        for observation in observations {
            guard observation.rssi.isFinite, config.validRSSIRange.contains(observation.rssi) else {
                droppedObservations += 1
                continue
            }
            guard let j = model.beaconIndex[observation.beacon] else { continue }
            sums[j] += observation.rssi
            counts[j] += 1
        }
        var heard: [(index: Int, rssi: Double)] = []
        var silent: [Int] = []
        for j in 0..<beaconCount {
            if counts[j] > 0 { heard.append((j, sums[j] / Double(counts[j]))) } else { silent.append(j) }
        }

        if let last = lastUpdateTime {
            predict(dt: max(t - last, 0))
            diffuseOffsets()
        }
        lastUpdateTime = t

        applyLikelihood(heard: heard, silent: silent)
        if !heard.isEmpty { lastHeardTime = t }
        let result = readOut(t: t, heard: heard.count)
        if !heard.isEmpty || output != nil { output = result }
        return result
    }

    /// Convenience for tests and vectors: observations by beacon name.
    @discardableResult
    public func step(t: TimeInterval, observations: [String: Double]) -> GridBayesOutput {
        step(t: t, observations: observations.keys.sorted().map { (beacon: $0, rssi: observations[$0] ?? .nan) })
    }

    private func applyLikelihood(heard: [(index: Int, rssi: Double)], silent: [Int]) {
        let n = cellCount, o = offsetCount
        let sigma2 = config.sigmaDB * config.sigmaDB
        let useSilent = config.missWeight > 0 && !silent.isEmpty
        model.mu.withUnsafeBufferPointer { mu in
            logLikelihood.withUnsafeMutableBufferPointer { ll in
                for slice in 0..<o {
                    let offset = config.offsetsDB[slice]
                    let base = slice * n
                    for i in 0..<n {
                        var value = 0.0
                        if !heard.isEmpty {
                            var sum = 0.0
                            for beacon in heard {
                                let residual = beacon.rssi - offset - mu[beacon.index * n + i]
                                sum += residual * residual
                            }
                            value = -0.5 * sum / sigma2
                        }
                        if useSilent {
                            var sum = 0.0
                            for j in silent {
                                sum += GridBayesMath.logPhi((config.detectionThresholdDBm - offset - mu[j * n + i]) / config.missSigmaDB)
                            }
                            value += config.missWeight * sum
                        }
                        ll[base + i] = value
                    }
                }
            }
        }
        var maximum = -Double.infinity
        for value in logLikelihood where value > maximum { maximum = value }
        var total = 0.0
        if maximum.isFinite {
            for index in joint.indices {
                joint[index] *= exp(logLikelihood[index] - maximum)
                total += joint[index]
            }
        }
        if maximum.isFinite, total.isFinite, total > 0 {
            for index in joint.indices { joint[index] /= total }
        } else {
            degenerateResets += 1
            fillUniform()
        }
        let floor = config.floorProbability
        let share = floor / Double(joint.count)
        for index in joint.indices { joint[index] = (1 - floor) * joint[index] + share }
    }

    // MARK: - Read-out (D7)

    /// Belief marginal over the offsets.
    public var offsetMarginal: [Double] {
        let n = cellCount
        return (0..<offsetCount).map { slice in
            var sum = 0.0
            for i in 0..<n { sum += joint[slice * n + i] }
            return sum
        }
    }

    /// Belief marginal over the cells (`b`).
    public var cellMarginal: [Double] {
        let n = cellCount
        var b = [Double](repeating: 0, count: n)
        for slice in 0..<offsetCount {
            for i in 0..<n { b[i] += joint[slice * n + i] }
        }
        return b
    }

    private func readOut(t: TimeInterval, heard: Int) -> GridBayesOutput {
        let n = cellCount
        let b = cellMarginal
        var meanX = 0.0, meanY = 0.0, maxB = 0.0
        for i in 0..<n {
            meanX += b[i] * model.centreX[i]
            meanY += b[i] * model.centreY[i]
            if b[i] > maxB { maxB = b[i] }
        }
        var cxx = 0.0, cxy = 0.0, cyy = 0.0
        for i in 0..<n {
            let dx = model.centreX[i] - meanX, dy = model.centreY[i] - meanY
            cxx += b[i] * dx * dx
            cxy += b[i] * dx * dy
            cyy += b[i] * dy * dy
        }

        // Score of the point read-out: squared distance to the mean minus the pull of the belief maximum.
        let pull = config.pullStrength
        var scores = [Double](repeating: 0, count: n)
        var best = 0, second = -1
        for i in 0..<n {
            let dx = model.centreX[i] - meanX, dy = model.centreY[i] - meanY
            let score = dx * dx + dy * dy - pull * b[i] / maxB
            scores[i] = score
            if score < scores[best] { best = i }
        }
        for i in 0..<n where i != best {
            if second < 0 || scores[i] < scores[second] { second = i }
        }
        let margin = second >= 0 ? scores[second] - scores[best] : Double.infinity
        let unrestricted = best

        // Reachability and relocalisation (D7).
        var chosen = unrestricted
        var relocalised = false
        if let adopted = adoptedCell {
            let elapsed = max(t - adoptedTime, 0)
            let depth = Int((config.walkingSpeedMps * elapsed + GridBayesConfig.timeSlack).rounded(.down))
            markReachable(from: adopted, depth: depth)
            var restricted = -1
            for i in 0..<n where distance[i] >= 0 {
                if restricted < 0 || scores[i] < scores[restricted] { restricted = i }
            }
            chosen = restricted >= 0 ? restricted : adopted
            if heard > 0, distance[unrestricted] < 0 {
                var outside = 0.0
                for i in 0..<n where distance[i] < 0 { outside += b[i] }
                if outside > config.relocalisationMass {
                    if relocationCell == unrestricted {
                        if t - relocationStart >= config.relocalisationSeconds - GridBayesConfig.timeSlack {
                            chosen = unrestricted
                            relocalised = true
                            relocationCell = nil
                        }
                    } else {
                        relocationCell = unrestricted
                        relocationStart = t
                    }
                } else {
                    relocationCell = nil
                }
            } else {
                relocationCell = nil
            }
            if chosen != adopted {
                adoptedCell = chosen
                adoptedTime = t
            }
        } else {
            adoptedCell = chosen
            adoptedTime = t
        }

        let radius2 = config.confidenceRadiusMeters * config.confidenceRadiusMeters
        func mass(around cell: Int) -> Double {
            var sum = 0.0
            let px = model.centreX[cell], py = model.centreY[cell]
            for i in 0..<n {
                let dx = model.centreX[i] - px, dy = model.centreY[i] - py
                if dx * dx + dy * dy <= radius2 { sum += b[i] }
            }
            return sum
        }

        var aisleMass = [Double](repeating: 0, count: model.labelCount)
        for i in 0..<n { aisleMass[model.cellLabel[i]] += b[i] }
        let label = model.cellLabel[chosen]
        var ranked = (1..<max(model.labelCount, 1)).map { $0 }
        ranked.sort { aisleMass[$0] == aisleMass[$1] ? $0 < $1 : aisleMass[$0] > aisleMass[$1] }
        let top3 = ranked.prefix(3).filter { aisleMass[$0] > 0 }.map {
            GridBayesOutput.AisleProbability(label: $0, id: model.grid.aisleIDs[$0 - 1], probability: aisleMass[$0])
        }

        let offsetMarginal = self.offsetMarginal
        var offsetMean = 0.0
        for slice in 0..<offsetCount { offsetMean += offsetMarginal[slice] * config.offsetsDB[slice] }

        return GridBayesOutput(
            t: t, cellIndex: chosen, pointX: model.centreX[chosen], pointY: model.centreY[chosen],
            meanX: meanX, meanY: meanY, covarianceXX: cxx, covarianceXY: cxy, covarianceYY: cyy,
            spreadRadiusMeters: (cxx + cyy).squareRoot(), confidence: mass(around: chosen),
            aisleLabel: label, aisleProbability: label > 0 ? aisleMass[label] : 0, aisleMass: aisleMass, aisleTop3: top3,
            openAreaMass: aisleMass[0], offsetMeanDB: offsetMean, heardCount: heard, relocalised: relocalised,
            unrestrictedCellIndex: unrestricted, unrestrictedConfidence: mass(around: unrestricted), unrestrictedMargin: margin
        )
    }

    /// Breadth-first distances (in cells along open edges, 1 m each) from `start`; `distance[i] < 0` = not reachable
    /// within `depth` steps.
    private func markReachable(from start: Int, depth: Int) {
        for i in distance.indices { distance[i] = -1 }
        distance[start] = 0
        var queue = [start]
        var head = 0
        while head < queue.count {
            let cell = queue[head]
            head += 1
            guard distance[cell] < depth else { continue }
            for k in 0..<4 {
                let next = model.neighbours[4 * cell + k]
                if next >= 0, distance[next] < 0 {
                    distance[next] = distance[cell] + 1
                    queue.append(next)
                }
            }
        }
    }

    /// Test hook: replaces the belief (must have `offsetCount * cellCount` entries) and optionally the last update time.
    func setState(joint values: [Double], lastUpdateTime time: TimeInterval? = nil) {
        precondition(values.count == joint.count)
        joint = values
        if let time { lastUpdateTime = time }
    }

    /// Cell index nearest to a map point (first minimal index), for calibration.
    func nearestCell(x: Double, y: Double) -> Int {
        var best = 0
        var bestDistance = Double.infinity
        for i in 0..<cellCount {
            let dx = model.centreX[i] - x, dy = model.centreY[i] - y
            let d = dx * dx + dy * dy
            if d < bestDistance { bestDistance = d; best = i }
        }
        return best
    }
}
