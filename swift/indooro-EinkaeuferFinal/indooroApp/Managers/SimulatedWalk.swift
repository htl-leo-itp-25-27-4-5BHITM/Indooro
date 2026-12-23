#if DEBUG
import CoreGraphics
import Foundation
import IndooroNavigation

/// Moves the shopper along the active route, so that a tour can be shown without beacons. It only produces positions
/// with source `.simulated`; estimator, beacon buffers and recordings are not involved.
///
/// The route ends at the active stop. There the walk stands still until the stop is completed or skipped, then
/// `NavigationSession` builds the next route from the same position. Without a route it stands still, too.
@MainActor
final class SimulatedWalk {
    nonisolated deinit {}

    /// Metres per second.
    static let speed = 1.2
    private static let interval: TimeInterval = 0.25

    private let beaconManager: BeaconManager
    private let navigationSession: NavigationSession
    private var timer: Timer?
    private var time = Date().timeIntervalSince1970
    private var route = NavigationRoute.empty
    /// Metres already walked on `route`.
    private var walked = 0.0

    init(beaconManager: BeaconManager, navigationSession: NavigationSession) {
        self.beaconManager = beaconManager
        self.navigationSession = navigationSession
    }

    func start() {
        guard timer == nil else { return }
        time = Date().timeIntervalSince1970
        route = .empty
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step(by: Self.interval) }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// One step of `seconds`; the timer calls it, tests call it without waiting.
    func step(by seconds: TimeInterval) {
        time += seconds
        if navigationSession.navigationRoute != route {
            route = navigationSession.navigationRoute
            walked = 0
        } else {
            walked += Self.speed * seconds
        }
        guard let point = Self.point(on: route.cgPoints, after: walked) ?? beaconManager.userPosition else { return }
        beaconManager.publishSimulatedPosition(point, at: time)
    }

    /// Point `metres` after the start of `points`, at most the last one; `nil` without points.
    static func point(on points: [CGPoint], after metres: Double) -> CGPoint? {
        var left = metres
        for (from, to) in zip(points, points.dropFirst()) {
            let length = hypot(to.x - from.x, to.y - from.y)
            if length > 0, left < length {
                return CGPoint(x: from.x + (to.x - from.x) * left / length, y: from.y + (to.y - from.y) * left / length)
            }
            left -= length
        }
        return points.last
    }
}
#endif
