import Foundation
import IndooroNavigationTestKit
import XCTest
@testable import IndooroNavigation

/// F2: `PoseFusionService` (jump gate plus confidence EMA).
enum PoseFusionProperties {
    static func distance(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
        let d = a - b
        return (d.x * d.x + d.y * d.y).squareRoot()
    }

    /// Defaults half of the time, otherwise values in the neighbourhood of `StabilizedNavigationConfig.swift`
    /// (alpha 0.18 to 0.46, speed 2.5, margin 0.85, confirmations 3, radius 1.275).
    static func randomConfig(_ rng: inout SplitMix64) -> PoseFusionConfig {
        var config = PoseFusionConfig()
        if rng.nextBool() { return config }
        let high = Float(rng.nextDouble(in: 0.2...1))
        config.estimatorHighConfidenceAlpha = high
        config.estimatorLowConfidenceAlpha = Float(rng.nextDouble(in: 0...Double(high)))
        config.maxPlausibleSpeed = Float(rng.nextDouble(in: 0.5...5))
        config.jumpMargin = Float(rng.nextDouble(in: 0.2...2))
        config.jumpConfirmations = rng.nextInt(in: 1...5)
        config.jumpClusterRadius = Float(rng.nextDouble(in: 0.3...3))
        return config
    }

    static func randomConfidence(_ rng: inout SplitMix64) -> Float {
        switch rng.nextInt(in: 0...7) {
        case 0: return .nan
        case 1: return -Float(rng.nextDouble(in: 0...5))
        case 2: return 1 + Float(rng.nextDouble(in: 0...5))
        case 3: return rng.nextBool() ? .infinity : -.infinity
        default: return Float(rng.nextUnit())
        }
    }

    static func f2(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("F2", iterations: 200, environment: environment) { rng, index in
            let service = PoseFusionService(config: randomConfig(&rng))
            var time = rng.nextDouble(in: 0...1_000_000)
            var previous: SIMD2<Float>?
            for step in 0..<growingSize(caseIndex: index, minimum: 2, maximum: 60) {
                time += rng.nextDouble(in: 0.05...2)
                let finite = rng.nextInt(in: 0...5) != 0
                let solved: SIMD2<Float>
                if finite {
                    let base = previous ?? SIMD2<Float>(Float(rng.nextDouble(in: -50...50)), Float(rng.nextDouble(in: -50...50)))
                    let spread = rng.nextInt(in: 0...3) == 0 ? 30.0 : 1.5
                    solved = base + SIMD2<Float>(Float(rng.nextDouble(in: -spread...spread)), Float(rng.nextDouble(in: -spread...spread)))
                } else {
                    solved = rng.element(of: [
                        SIMD2<Float>(.nan, 1), SIMD2<Float>(2, .nan), SIMD2<Float>(.infinity, 0), SIMD2<Float>(0, -.infinity),
                    ])
                }
                let before = service.estimate
                let result = service.update(solvedPoint: solved, confidence: randomConfidence(&rng), timestamp: time)

                if !finite {
                    if let before {
                        guard let result, result.wasHeld, result.point == before else { return "step \(step): non-finite point did not return the held estimate" }
                    } else if result != nil { return "step \(step): non-finite point before the first estimate returned a value" }
                    if service.estimate != before { return "step \(step): non-finite point changed the estimate" }
                    continue
                }
                guard let result else { return "step \(step): finite point returned nil" }
                if !(result.point.x.isFinite && result.point.y.isFinite) { return "step \(step): non-finite output \(result.point)" }
                if service.estimate != result.point { return "step \(step): estimate differs from the returned point" }
                if let before {
                    if result.wasHeld, result.point != before { return "step \(step): a held result moved" }
                    // Smoothing lies on the segment before -> solved (a confirmed jump is its end point).
                    let toSolved = solved - before
                    let toResult = result.point - before
                    let length = distance(solved, before)
                    if length > 1e-3 {
                        let t = (toResult.x * toSolved.x + toResult.y * toSolved.y) / (length * length)
                        let cross = abs(toResult.x * toSolved.y - toResult.y * toSolved.x) / length
                        if t < -1e-4 || t > 1 + 1e-4 || cross > 1e-3 * max(1, length / 10) {
                            return "step \(step): \(result.point) is not on the segment \(before) -> \(solved) (t \(t), off by \(cross))"
                        }
                    }
                    if distance(result.point, solved) > distance(before, solved) + 1e-3 {
                        return "step \(step): output is farther from the solved point than the previous estimate"
                    }
                } else if result.point != solved || result.wasHeld {
                    return "step \(step): first point was not taken as is"
                }
                previous = result.point
            }
            return nil
        }
    }

    static func jump(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("F2.jump", iterations: 200, environment: environment) { rng, _ in
            var config = PoseFusionConfig()
            config.jumpConfirmations = rng.nextInt(in: 1...5)
            config.maxPlausibleSpeed = Float(rng.nextDouble(in: 0.5...3))
            config.jumpMargin = Float(rng.nextDouble(in: 0.2...1.5))
            config.jumpClusterRadius = Float(rng.nextDouble(in: 0.3...3))
            let confirmations = config.jumpConfirmations
            let service = PoseFusionService(config: config)
            let origin = SIMD2<Float>(Float(rng.nextDouble(in: -20...20)), Float(rng.nextDouble(in: -20...20)))
            var time = rng.nextDouble(in: 0...100_000)
            guard service.update(solvedPoint: origin, confidence: 1, timestamp: time) != nil else { return "no first estimate" }

            // Far enough that the gate (speed * elapsed + margin, elapsed grows while held) never admits it.
            let angle = Float(rng.nextDouble(in: 0...(2 * Double.pi)))
            let far = origin + SIMD2<Float>(cos(angle), sin(angle)) * 80
            func clustered() -> SIMD2<Float> {
                let radius = config.jumpClusterRadius * 0.5
                return far + SIMD2<Float>(Float(rng.nextDouble(in: -1...1)), Float(rng.nextDouble(in: -1...1))) * (radius / 1.5)
            }
            let step = 0.35
            for number in 1..<confirmations {
                time += step
                guard let held = service.update(solvedPoint: number == 1 ? far : clustered(), confidence: 1, timestamp: time) else { return "nil while held" }
                if !held.wasHeld || held.point != origin { return "confirmation \(number) of \(confirmations) did not hold the estimate" }
            }
            if confirmations >= 2 {
                // reset(to:) clears the pending candidate: the same number of confirmations is needed again.
                service.reset(to: origin, timestamp: time)
                time += step
                if let afterReset = service.update(solvedPoint: far, confidence: 1, timestamp: time), !afterReset.wasHeld {
                    return "reset(to:) did not clear the pending jump"
                }
                service.reset(to: origin, timestamp: time)
                for number in 1..<confirmations {
                    time += step
                    _ = service.update(solvedPoint: number == 1 ? far : clustered(), confidence: 1, timestamp: time)
                }
            }
            time += step
            let landing = service.update(solvedPoint: confirmations == 1 ? far : clustered(), confidence: 1, timestamp: time)
            guard let landing, !landing.wasHeld else { return "confirmation \(confirmations) did not accept the jump" }
            if confirmations == 1 { return landing.point == far ? nil : "single confirmation did not land on the far point" }
            return distance(landing.point, far) <= config.jumpClusterRadius ? nil : "jump landed at \(landing.point), not at the far cluster"
        }
    }
}

final class PoseFusionPropertyTests: XCTestCase {
    func testF2OutputFiniteSmoothedAlongSegmentAndNonFiniteIgnored() {
        assertProperty(PoseFusionProperties.f2())
    }

    func testF2JumpNeedsExactlyTheConfiguredConfirmations() {
        assertProperty(PoseFusionProperties.jump())
    }

    func testSpecScenarioJumpWithDefaultConfig() {
        let service = PoseFusionService(config: PoseFusionConfig())
        XCTAssertNotNil(service.update(solvedPoint: SIMD2(5, 5), confidence: 1, timestamp: 0))
        let far = SIMD2<Float>(40, 40)
        let confirmations = PoseFusionConfig().jumpConfirmations
        for number in 1..<confirmations {
            let held = service.update(solvedPoint: far, confidence: 1, timestamp: 0.35 * Double(number))
            XCTAssertEqual(held?.wasHeld, true)
            XCTAssertEqual(held?.point, SIMD2<Float>(5, 5))
        }
        let landed = service.update(solvedPoint: far, confidence: 1, timestamp: 0.35 * Double(confirmations))
        XCTAssertEqual(landed?.point, far)
        XCTAssertEqual(landed?.wasHeld, false)
    }
}
