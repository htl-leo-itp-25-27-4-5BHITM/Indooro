import Foundation

/// Numeric helpers of the grid Bayes estimator (Foundation only).
enum GridBayesMath {
    /// Below this argument the asymptotic series is used, above it `erfc`. Platform note: `erfc` (Glibc, Darwin)
    /// is accurate to about 1e-15 relative down to the underflow at about -37, so the switch is placed where the
    /// five-term series is accurate to far better than 1e-9 (|error| < 1e4 / x^12 < 3e-12 at -20).
    static let asymptoticThreshold = -20.0

    /// Natural logarithm of the standard normal distribution function, `log Phi(x)`; finite for every finite `x`
    /// (design D5). Tested against `scipy.special.log_ndtr` (vector `logphi-table`).
    static func logPhi(_ x: Double) -> Double {
        if x > asymptoticThreshold {
            return log(0.5 * erfc(-x / 2.0.squareRoot()))
        }
        // Phi(x) = phi(x)/(-x) * (1 - 1/x^2 + 3/x^4 - 15/x^6 + 105/x^8 - 945/x^10 + ...)
        let inv2 = 1.0 / (x * x)
        let series = 1.0 - inv2 * (1.0 - 3.0 * inv2 * (1.0 - 5.0 * inv2 * (1.0 - 7.0 * inv2 * (1.0 - 9.0 * inv2))))
        return -0.5 * x * x - log(-x) - 0.5 * log(2.0 * Double.pi) + log(series)
    }

    /// Subtracts the maximum, so that `exp` of the result is at most 1. Returns the maximum (`-inf` for empty).
    static func subtractMaximum(_ values: inout [Double]) -> Double {
        var maximum = -Double.infinity
        for value in values where value > maximum { maximum = value }
        if maximum.isFinite {
            for index in values.indices { values[index] -= maximum }
        }
        return maximum
    }
}
